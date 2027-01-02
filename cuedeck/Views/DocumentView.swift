import SwiftUI
import UniformTypeIdentifiers

/// Main window of a project: slide list on the left, current slide with block palette and speaker notes in the
/// middle, inspector on the right. Arrow keys change slides while the slide area has focus, or move the selected
/// block.
struct DocumentView: View {
    @Binding var document: CuedeckDocument
    let fileURL: URL?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.newDocument) private var newDocument
    @Environment(\.undoManager) private var undoManager
    @Environment(\.controlActiveState) private var controlActiveState
    @State private var index = 0
    @State private var presentation: PresentationSession?
    @State private var windowID = UUID()
    @State private var importing = false
    @State private var importError = ""
    @State private var statusMessage = ""
    @State private var importingBlocks = false
    @State private var replacingSlide: Int?
    @State private var confirmingResultsReset = false
    @State private var resultsStore = ResultsStore()
    @State private var saving = DocumentSaving()
    @State private var online = OnlineSync()
    @State private var isSharing = false
    @State private var isUploading = false
    @State private var selection = SlideSelection()
    @State private var preview = AnimationPreview()
    @State private var transitionPreview = TransitionPreview()
    @State private var pickingFiles = false
    @State private var replacingContent = false
    @State private var showsInspector = true
    @State private var columnHeight: CGFloat = 0
    @State private var inspectorTab = InspectorView.Tab.block
    @FocusState private var canvasFocused: Bool

    private var slides: [Slide] { document.project.slides }
    private var currentSlide: Slide? { slides.indices.contains(index) ? slides[index] : nil }
    private var editor: ProjectEditor {
        ProjectEditor(document: $document, undoManager: undoManager, isEditable: canEdit)
    }
    private var editing: SlideEditing { SlideEditing(editor: editor, slideIndex: index) }
    /// False for a presentation that was shared for viewing only.
    private var canEdit: Bool { online.canEdit }
    /// Blocks are locked while presenting.
    private var isEditable: Bool { presentation == nil && canEdit }
    private var documentTitle: String { fileURL?.deletingPathExtension().lastPathComponent ?? "Unbenannt" }

    var body: some View {
        NavigationSplitView {
            SlideListView(
                document: document, results: resultsStore.results, index: $index, isEditable: isEditable,
                editing: editing, onActivate: { canvasFocused = true }, onReplace: { replacingSlide = $0 }
            )
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                BlockPalette(isEnabled: isEditable && currentSlide != nil) { presetID in
                    add(presetID)
                }
                Divider()
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    if let slide = currentSlide {
                        EditableSlideStage(
                            deck: document.surfaces, index: index, slide: slide,
                            isEditable: isEditable && !transitionPreview.isRunning, selection: selection,
                            editing: editing, motion: preview.motion, onActivate: { canvasFocused = true }
                        )
                        .overlay {
                            if let scene = transitionPreview.scene, let images = transitionPreview.images {
                                SceneStage(images: images, scene: scene, change: transitionPreview.change)
                            }
                        }
                        .environment(\.blockContext, editorBlockContext)
                        .padding(24)
                    } else {
                        ContentUnavailableView(
                            "Noch keine Folien", systemImage: "rectangle.stack",
                            description: Text(
                                "Mit «Neue Folie» links selbst gestalten, oder SVG- und PNG-Dateien über «Folien "
                                    + "importieren» hinzufügen."))
                    }
                }
                .contentShape(Rectangle())
                .focusable()
                .focusEffectDisabled()
                .focused($canvasFocused)
                .onKeyPress(phases: [.down, .repeat], action: handleCanvasKey)
                .onTapGesture {
                    selection.ids = []
                    canvasFocused = true
                }
                .onCopyCommand { copySelection() }
                .onCutCommand { copySelection(andDelete: true) }
                .onPasteCommand(of: [.cuedeckElements, .fileURL, .plainText] + BlockRegistry.fileTypes) { _ in paste() }
                .onCommand(#selector(NSResponder.selectAll(_:))) { selection.ids = Set(editing.blocks.map(\.id)) }
                .fileImporter(
                    isPresented: $pickingFiles, allowedContentTypes: BlockRegistry.fileTypes,
                    allowsMultipleSelection: true
                ) { result in
                    addFiles(result)
                }

                notesPane
                Divider()
                HStack {
                    Text(slides.isEmpty ? "Keine Folien" : "Folie \(index + 1) von \(slides.count)")
                        .monospacedDigit()
                    if let problem = saving.problem {
                        Text(problem).foregroundStyle(.red)
                    } else if !importError.isEmpty {
                        Text(importError).foregroundStyle(.red)
                    } else if !statusMessage.isEmpty {
                        Text(statusMessage).foregroundStyle(.secondary)
                    }
                    Spacer()
                    onlineStatus
                    Text(selection.ids.isEmpty ? "← → blättern" : "Pfeiltasten verschieben · Esc hebt Auswahl auf")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                columnHeight = $0
            }
            // Separate view from the slide importer: two fileImporters on one view do not both work.
            .fileImporter(isPresented: $importingBlocks, allowedContentTypes: [.json]) { result in
                importBlocks(result)
            }
            .inspector(
                isPresented: Binding(get: { showsInspector && canEdit }, set: { if canEdit { showsInspector = $0 } })
            ) {
                InspectorView(
                    project: document.project, results: resultsStore.results, editing: editing,
                    isEditable: isEditable,
                    selection: selection, preview: preview, transitionPreview: transitionPreview,
                    onPreviewTransition: previewTransition, tab: $inspectorTab,
                    onReplaceContent: { replacingContent = true }
                )
                .fileImporter(isPresented: $replacingContent, allowedContentTypes: BlockRegistry.fileTypes) { result in
                    replaceContent(result)
                }
                .inspectorColumnWidth(min: 280, ideal: 320, max: 460)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Zurück", systemImage: "chevron.left") { step(-1) }
                    .disabled(index <= 0)
                Button("Weiter", systemImage: "chevron.right") { step(1) }
                    .disabled(index >= slides.count - 1)
                Button(
                    currentSlide?.hidden == true ? "Folie einblenden" : "Folie ausblenden",
                    systemImage: currentSlide?.hidden == true ? "eye" : "eye.slash"
                ) {
                    toggleCurrentSlideHidden()
                }
                .help("Ausgeblendete Folien werden beim Präsentieren übersprungen")
                .disabled(currentSlide == nil || !canEdit)
                Button("Präsentieren", systemImage: "play.rectangle.fill") { startPresentation() }
                    .help("Präsentation ab aktueller Folie starten (⌘↩)")
                    .disabled(slides.isEmpty || presentation != nil)
                Button("Folien importieren", systemImage: "plus.rectangle.on.rectangle") { importing = true }
                    .disabled(!canEdit)
                onlineButton
                Button("Geräte", systemImage: "iphone.gen3") { openWindow(id: "devices") }
                    .help("Gerätemanager: Reihenfolge der iPhones festlegen (⇧⌘I)")
                Button("Prototyp-Labor", systemImage: "flask") { openWindow(id: "lab") }
                Button("Inspektor", systemImage: "sidebar.trailing") { showsInspector.toggle() }
                    .help("Inspektor ein- oder ausblenden")
            }
        }
        .fileImporter(
            isPresented: $importing, allowedContentTypes: [.svg, .png, .folder],
            allowsMultipleSelection: true
        ) { result in
            importSlides(result)
        }
        .onAppear {
            StartWindow.open = { openWindow(id: StartWindow.id) }
            StartWindow.openNew = { newDocument($0) }
            dismissWindow(id: StartWindow.id)
            canvasFocused = true
            openDocument()
            activateDocument()
        }
        .onDisappear {
            stopPreviews()
            online.stop()
            saving.stop()
            ActiveDocument.shared.deactivate(id: windowID)
            OpenDecks.shared.close(windowID)
            StartWindow.documentClosed()
        }
        .onChange(of: controlActiveState) { _, state in
            if state == .key { activateDocument() }
        }
        .onChange(of: currentSlide?.id) {
            selection.ids = []
            stopPreviews()
        }
        .onChange(of: isEditable) {
            selection.ids = []
            stopPreviews()
        }
        .onChange(of: document.assets.keys) { documentChanged() }
        .onChange(of: fileURL) {
            documentChanged()
            activateDocument()
        }
        .onChange(of: presentation == nil) { _, isIdle in online.isPaused = !isIdle }
        .sheet(isPresented: $isSharing) {
            if let deckID = online.deckID { ShareView(deckID: deckID) }
        }
        .modifier(ConflictDialog(saving: saving, document: $document))
        .onChange(of: document.project.slides) { _, newSlides in
            index = min(index, max(newSlides.count - 1, 0))
            presentation?.controller.replaceSlides(of: document)
            selection.keep(currentSlide?.blocks ?? [])
            stopPreviews()
        }
        .onChange(of: document.project) { _, project in
            presentation?.controller.replaceProject(project)
            ActiveDocument.shared.update(id: windowID, project: project)
            documentChanged()
        }
        .onChange(of: resultsStore.results) { _, results in
            presentation?.controller.timers.replaceResults(results)
            saving.documentChanged(document, fileURL: fileURL)
        }
        .onChange(of: KeyBindingStore.shared.bindings) { _, bindings in
            presentation?.controller.replaceKeyBindings(bindings)
        }
        .confirmationDialog("Ergebnisse zurücksetzen?", isPresented: $confirmingResultsReset) {
            Button("Zurücksetzen", role: .destructive) {
                resultsStore.clear(timers: document.project.timers.keys, fileURL: fileURL)
            }
        } message: {
            Text(
                "Die gestoppten Zeiten aller Timer werden gelöscht. Ergebnis-Bausteine zeigen danach wieder «?:??»."
            )
        }
        .focusedSceneValue(
            \.startPresentation,
            slides.isEmpty || presentation != nil ? nil : PresentationStarter(id: windowID) { startPresentation() }
        )
        .focusedSceneValue(
            \.documentActions,
            DocumentActions(
                id: windowID,
                resetResults: { confirmingResultsReset = true },
                importBlocks: canEdit ? { importingBlocks = true } : nil,
                replaceSlide: canEdit && slides.indices.contains(index) ? { replacingSlide = index } : nil,
                toggleSlideHidden: currentSlide == nil || !canEdit ? nil : { toggleCurrentSlideHidden() },
                currentSlideHidden: currentSlide?.hidden ?? false,
                addSlide: isEditable ? { addSlide() } : nil,
                duplicateSlide: isEditable && currentSlide != nil ? { index = editing.duplicateSlide(at: index) } : nil,
                deleteSlide: isEditable && currentSlide != nil ? { editing.deleteSlide(at: index) } : nil,
                // While typing in a block, these would act on the block instead of the text.
                selectedCount: isEditable && !selection.isTyping ? selection.ids.count : 0,
                duplicateBlocks: { selection.ids = editing.duplicate(selection.ids) },
                deleteBlocks: { editing.delete(selection.ids) },
                arrange: { editing.arrange(selection.ids, $0) }))
    }

    /// Makes this the document that the settings window and AI apps work on.
    private func activateDocument() {
        ActiveDocument.shared.activate(id: windowID, title: documentTitle, editor: editor)
        OpenDecks.shared.activate(
            OpenDeck(
                id: windowID, title: documentTitle, fileURL: fileURL, document: $document, undoManager: undoManager,
                isPresenting: { presentation != nil }, canEdit: { canEdit },
                report: { message in
                    importError = ""
                    statusMessage = message
                }))
    }

    // MARK: - Online

    private func documentChanged() {
        saving.documentChanged(document, fileURL: fileURL)
        online.documentChanged($document, fileURL: fileURL, undoManager: undoManager)
    }

    /// Shares an online presentation, or puts a copy of a normal file into the account.
    @ViewBuilder
    private var onlineButton: some View {
        if online.deckID != nil {
            if online.role == .owner {
                Button("Teilen", systemImage: "person.crop.circle.badge.plus") { isSharing = true }
                    .help("Links zum Ansehen und Bearbeiten")
            }
        } else if AccountStore.shared.email != nil {
            Button("Online stellen", systemImage: "icloud.and.arrow.up") { Task { await uploadCopy() } }
                .help("Eine Kopie im Konto speichern, zum Teilen")
                .disabled(isUploading)
        }
        Button("Startfenster", systemImage: "house") { openWindow(id: StartWindow.id) }
            .help("Letzte Präsentationen und Konto (⇧⌘O)")
    }

    @ViewBuilder
    private var onlineStatus: some View {
        if online.deckID != nil {
            switch online.state {
            case .saved: Text(canEdit ? "Online gesichert" : "Nur ansehen").foregroundStyle(.secondary)
            case .saving: Text("Wird online gesichert …").foregroundStyle(.secondary)
            case .failed(let reason): Text("Nicht online gesichert").foregroundStyle(.orange).help(reason)
            }
        }
    }

    private func uploadCopy() async {
        isUploading = true
        defer { isUploading = false }
        importError = ""
        statusMessage = "Wird hochgeladen …"
        do {
            _ = try await OnlineDecks().create(name: documentTitle, document: document)
            statusMessage = "Hochgeladen. Öffne die Kopie im Startfenster."
            openWindow(id: StartWindow.id)
        } catch {
            statusMessage = ""
            importError = OnlineError.text(for: error)
        }
    }

    /// Arrow keys move the selected block (⇧ in larger steps), otherwise they change slides.
    private func handleCanvasKey(_ press: KeyPress) -> KeyPress.Result {
        // The canvas gets keys before the text view on the slide.
        guard !selection.isTyping else { return .ignored }
        if !selection.ids.isEmpty, isEditable {
            let distance = press.modifiers.contains(.shift) ? 10.0 : 1.0
            switch press.key {
            case .leftArrow: editing.nudge(selection.ids, dx: -distance, dy: 0)
            case .rightArrow: editing.nudge(selection.ids, dx: distance, dy: 0)
            case .upArrow: editing.nudge(selection.ids, dx: 0, dy: -distance)
            case .downArrow: editing.nudge(selection.ids, dx: 0, dy: distance)
            // ⌫ arrives as U+007F, while `.delete` stands for U+0008.
            case .delete, .deleteForward, "\u{7F}": editing.delete(selection.ids)
            case .return: return editSelectedBlock()
            case .escape:
                if selection.mode != nil { selection.endEditing() } else { selection.ids = [] }
            default: return navigationKey(press)
            }
            return .handled
        }
        return navigationKey(press)
    }

    private func navigationKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
        switch press.key {
        case .leftArrow, .upArrow, .pageUp: step(-1)
        case .rightArrow, .downArrow, .pageDown, .space: step(1)
        default: return .ignored
        }
        return .handled
    }

    /// Hidden slides are skipped, as when presenting.
    private var previewTransition: (() -> Void)? {
        guard let earlier = slides[..<min(index, slides.count)].lastIndex(where: { !$0.hidden }) else { return nil }
        return {
            preview.stop()
            transitionPreview.play(document, from: earlier, to: index)
        }
    }

    private func stopPreviews() {
        preview.stop()
        transitionPreview.stop()
    }

    private func addSlide() {
        index = editing.addSlide()
        canvasFocused = true
    }

    /// Adds a block from the palette. Some types start editing it at once, e.g. text.
    private func add(_ presetID: String) {
        canvasFocused = true
        if BlockRegistry.presets.first(where: { $0.id == presetID })?.needsFile == true {
            pickingFiles = true
            return
        }
        guard let id = editing.add(presetID), let block = editing.blocks.first(where: { $0.id == id }) else { return }
        selection.ids = [id]
        if BlockRegistry.definition(for: block)?.editsNewBlocks == true {
            selection.beginEditing(block, isNew: true, in: editing)
        }
    }

    private func editSelectedBlock() -> KeyPress.Result {
        guard let block = editing.blocks.first(where: { $0.id == selection.single }),
            selection.beginEditing(block, in: editing)
        else { return .ignored }
        return .handled
    }

    private func addFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        let contents = urls.compactMap { BlockRegistry.content(ofFile: $0) }
        importError = contents.count < urls.count ? "Nicht jede Datei lässt sich verwenden." : ""
        if !contents.isEmpty { selection.ids = editing.add(contents) }
        canvasFocused = true
    }

    private func replaceContent(_ result: Result<URL, Error>) {
        guard case .success(let url) = result, let id = selection.single else { return }
        guard let content = BlockRegistry.content(ofFile: url) else {
            importError = "«\(url.lastPathComponent)» lässt sich nicht verwenden."
            return
        }
        importError = ""
        editing.replaceContent(of: id, with: content)
    }

    private func copySelection(andDelete deletes: Bool = false) -> [NSItemProvider] {
        let blocks = editing.blocks.filter { selection.ids.contains($0.id) }
        guard !blocks.isEmpty, !deletes || isEditable else { return [] }
        let content = BlockClipboard(blocks, on: currentSlide, from: document)
        if deletes { editing.delete(selection.ids) }
        return [content.itemProvider]
    }

    /// Blocks, or whatever a block type can use, e.g. pictures or text.
    private func paste() {
        guard isEditable, currentSlide != nil else { return }
        let pasteboard = NSPasteboard.general
        if let content = BlockClipboard.read(from: pasteboard) {
            selection.ids = editing.paste(content)
            return
        }
        let contents = BlockRegistry.contents(of: pasteboard)
        if !contents.isEmpty { selection.ids = editing.add(contents) }
    }

    private func toggleCurrentSlideHidden() {
        guard let slide = currentSlide else { return }
        editing.setHidden(!slide.hidden, slide: index)
    }

    private var editorBlockContext: BlockContext {
        BlockContext(
            results: resultsStore.results, media: document.assets,
            slotLabels: document.project.sources.mapValues(\.label))
    }

    /// Takes over what had not reached the file before a crash, and starts saving and syncing.
    private func openDocument() {
        let start = saving.start(document, fileURL: fileURL)
        if start.document.project != document.project {
            document = start.document
            // Undo would bring back the state from before the crash.
            undoManager?.removeAllActions()
        }
        let hasNewerResults = resultsStore.load(project: start.document.project, fileURL: fileURL)
        if let message = start.message {
            statusMessage = message
        } else if hasNewerResults {
            statusMessage = "Timer-Ergebnisse aus der Sicherung wiederhergestellt."
        }
        online.start(
            document: $document, fileURL: fileURL, undoManager: undoManager, saving: saving, syncData: start.syncData)
    }

    private func importBlocks(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            var project = document.project
            let count = try BlockImport.decode(data).apply(to: &project)
            project.updateBlocks(since: document.project)
            document.project = project
            importError = ""
            statusMessage = "\(count) Bausteine aus «\(url.lastPathComponent)» übernommen."
        } catch {
            statusMessage = ""
            importError = error.localizedDescription
        }
    }

    private var notesPane: some View {
        NotesPane(slide: currentSlide, isEditable: canEdit, availableHeight: columnHeight) { slideID, notes in
            guard let target = slides.firstIndex(where: { $0.id == slideID }) else { return }
            document.project.slides[target].notes = notes
        }
        // Yet another view, because only one fileImporter per view works.
        .fileImporter(
            isPresented: Binding(get: { replacingSlide != nil }, set: { if !$0 { replacingSlide = nil } }),
            allowedContentTypes: [.svg, .png]
        ) { result in
            if let target = replacingSlide { replaceSlide(at: target, with: result) }
            replacingSlide = nil
        }
    }

    private func replaceSlide(at target: Int, with result: Result<URL, Error>) {
        guard case .success(let url) = result, slides.indices.contains(target) else { return }
        guard let file = SlideFile.read([url]).first else {
            statusMessage = ""
            importError = "«\(url.lastPathComponent)» ist keine SVG- oder PNG-Datei."
            return
        }
        document.replacePicture(at: target, with: file)
        presentation?.controller.replaceSlides(of: document)
        index = target
        importError = ""
        statusMessage = "Folie \(target + 1) durch «\(url.lastPathComponent)» ersetzt."
    }

    /// Starts presenting from the current slide.
    private func startPresentation() {
        guard !slides.isEmpty, presentation == nil else { return }
        selection.ids = []
        let controller = PresentationController(
            document: document, results: resultsStore.results, startIndex: index,
            keyBindings: KeyBindingStore.shared.bindings)
        controller.timers.onResultsChanged = { resultsStore.store($0, fileURL: fileURL) }
        let session = PresentationSession(controller: controller) { lastIndex in
            index = lastIndex
            presentation = nil
            canvasFocused = true
        }
        presentation = session
        session.start()
    }

    private func step(_ delta: Int) {
        guard !slides.isEmpty else { return }
        index = min(max(index + delta, 0), slides.count - 1)
    }

    /// Imports several pictures or a folder, ordered by file name.
    private func importSlides(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        let files = SlideFile.read(urls)
        guard !files.isEmpty else {
            importError = "Keine SVG- oder PNG-Dateien gefunden."
            return
        }
        importError = ""
        let firstNew = slides.count
        var updated = document
        for file in files { updated.append(file) }
        document = updated
        index = firstNew
        canvasFocused = true
    }
}

extension FocusedValues {
    /// For the "Präsentieren" menu command (⌘↩) in the active document window.
    @Entry var startPresentation: PresentationStarter?
    @Entry var documentActions: DocumentActions?
}

/// Menu commands of the focused document window. Compared by window id for the same reason as
/// `PresentationStarter`.
struct DocumentActions: Equatable {
    let id: UUID
    let resetResults: () -> Void
    /// nil when the presentation is shared for viewing only.
    let importBlocks: (() -> Void)?
    /// nil when there is no slide to replace.
    let replaceSlide: (() -> Void)?
    let toggleSlideHidden: (() -> Void)?
    let currentSlideHidden: Bool
    /// nil when slides cannot be changed now.
    let addSlide: (() -> Void)?
    let duplicateSlide: (() -> Void)?
    let deleteSlide: (() -> Void)?
    /// Blocks that the commands below act on.
    let selectedCount: Int
    let duplicateBlocks: () -> Void
    let deleteBlocks: () -> Void
    let arrange: (BlockArrangement) -> Void

    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && (a.replaceSlide == nil) == (b.replaceSlide == nil)
            && (a.importBlocks == nil) == (b.importBlocks == nil)
            && (a.toggleSlideHidden == nil) == (b.toggleSlideHidden == nil)
            && a.currentSlideHidden == b.currentSlideHidden && a.selectedCount == b.selectedCount
            && (a.addSlide == nil) == (b.addSlide == nil) && (a.duplicateSlide == nil) == (b.duplicateSlide == nil)
    }
}

/// Compared by window id so SwiftUI does not rebuild the menus on every change.
struct PresentationStarter: Equatable {
    let id: UUID
    let run: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}
