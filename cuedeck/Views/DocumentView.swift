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
    @State private var online = OnlineSync()
    @State private var isSharing = false
    @State private var isUploading = false
    @State private var selectedBlockID: String?
    @State private var showsInspector = true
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
            List(
                selection: Binding<Int?>(
                    get: { slides.indices.contains(index) ? index : nil },
                    set: {
                        if let newIndex = $0 {
                            index = newIndex
                            canvasFocused = true
                        }
                    }
                )
            ) {
                ForEach(Array(slides.enumerated()), id: \.offset) { i, slide in
                    HStack(spacing: 8) {
                        Text("\(i + 1)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .trailing)
                        // Native thumbnails: one web view per list row would be too heavy.
                        SlideView(data: document.assets[slide.file], renderer: .native)
                            .frame(width: 112)
                            .opacity(slide.hidden ? 0.35 : 1)
                            .overlay(alignment: .bottomTrailing) {
                                if slide.hidden {
                                    Image(systemName: "eye.slash.fill")
                                        .font(.caption)
                                        .padding(3)
                                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
                                        .padding(3)
                                }
                            }
                    }
                    .tag(i)
                    .help(slide.hidden ? "Ausgeblendet: wird beim Präsentieren übersprungen" : "")
                    .contextMenu {
                        Button(slide.hidden ? "Folie einblenden" : "Folie ausblenden") {
                            editing.setHidden(!slide.hidden, slide: i)
                        }
                        .disabled(!canEdit)
                        Button("Folie ersetzen …") { replacingSlide = i }
                            .disabled(!canEdit)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                BlockPalette(isEnabled: isEditable && currentSlide != nil) { typeID in
                    selectedBlockID = editing.add(type: typeID)
                    canvasFocused = true
                }
                Divider()
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    if let slide = currentSlide {
                        EditableSlideStage(
                            deck: slides.map { document.assets[$0.file] }, index: index, blocks: slide.blocks,
                            isEditable: isEditable, selection: $selectedBlockID, editing: editing,
                            onActivate: { canvasFocused = true }
                        )
                        .environment(\.blockContext, editorBlockContext)
                        .padding(24)
                    } else {
                        ContentUnavailableView(
                            "Noch keine Folien", systemImage: "rectangle.stack",
                            description: Text("SVG-Dateien oder einen Ordner über «Folien importieren» hinzufügen."))
                    }
                }
                .contentShape(Rectangle())
                .focusable()
                .focusEffectDisabled()
                .focused($canvasFocused)
                .onKeyPress(phases: [.down, .repeat], action: handleCanvasKey)
                .onTapGesture { canvasFocused = true }

                Divider()
                notesEditor
                Divider()
                HStack {
                    Text(slides.isEmpty ? "Keine Folien" : "Folie \(index + 1) von \(slides.count)")
                        .monospacedDigit()
                    if !importError.isEmpty {
                        Text(importError).foregroundStyle(.red)
                    } else if !statusMessage.isEmpty {
                        Text(statusMessage).foregroundStyle(.secondary)
                    }
                    Spacer()
                    onlineStatus
                    Text(selectedBlockID == nil ? "← → blättern" : "Pfeiltasten verschieben · Esc hebt Auswahl auf")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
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
                    selection: $selectedBlockID, tab: $inspectorTab
                )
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
            isPresented: $importing, allowedContentTypes: [.svg, .folder],
            allowsMultipleSelection: true
        ) { result in
            importSlides(result)
        }
        .onAppear {
            StartWindow.open = { openWindow(id: StartWindow.id) }
            dismissWindow(id: StartWindow.id)
            canvasFocused = true
            recoverResults()
            online.start(document: $document, fileURL: fileURL, undoManager: undoManager)
            ActiveDocument.shared.activate(id: windowID, title: documentTitle, editor: editor)
        }
        .onDisappear {
            online.stop()
            ActiveDocument.shared.deactivate(id: windowID)
            StartWindow.documentClosed()
        }
        .onChange(of: controlActiveState) { _, state in
            if state == .key { ActiveDocument.shared.activate(id: windowID, title: documentTitle, editor: editor) }
        }
        .onChange(of: index) {
            selectedBlockID = nil
        }
        .onChange(of: document.assets) { syncOnline() }
        .onChange(of: fileURL) { syncOnline() }
        .onChange(of: presentation == nil) { _, isIdle in online.isPaused = !isIdle }
        .sheet(isPresented: $isSharing) {
            if let deckID = online.deckID { ShareView(deckID: deckID) }
        }
        .onChange(of: document.project.slides) { _, newSlides in
            presentation?.controller.replaceSlides(newSlides, assets: document.assets)
            if let selectedBlockID, !(currentSlide?.blocks.contains { $0.id == selectedBlockID } ?? false) {
                self.selectedBlockID = nil
            }
        }
        .onChange(of: document.project) { _, project in
            presentation?.controller.replaceProject(project)
            ActiveDocument.shared.update(id: windowID, project: project)
            syncOnline()
        }
        .onChange(of: resultsStore.results) { _, results in
            presentation?.controller.timers.replaceResults(results)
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
                duplicateBlock: selectedBlockID == nil || !isEditable ? nil : { duplicateSelectedBlock() },
                deleteBlock: selectedBlockID == nil || !isEditable ? nil : { deleteSelectedBlock() }))
    }

    // MARK: - Online

    private func syncOnline() {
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
        if let id = selectedBlockID, isEditable {
            let distance = press.modifiers.contains(.shift) ? 10.0 : 1.0
            switch press.key {
            case .leftArrow: editing.nudge(id, dx: -distance, dy: 0)
            case .rightArrow: editing.nudge(id, dx: distance, dy: 0)
            case .upArrow: editing.nudge(id, dx: 0, dy: -distance)
            case .downArrow: editing.nudge(id, dx: 0, dy: distance)
            case .delete, .deleteForward: deleteSelectedBlock()
            case .escape: selectedBlockID = nil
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

    private func duplicateSelectedBlock() {
        guard let id = selectedBlockID else { return }
        selectedBlockID = editing.duplicate(id) ?? id
    }

    private func deleteSelectedBlock() {
        guard let id = selectedBlockID else { return }
        editing.delete(id)
        selectedBlockID = nil
    }

    private func toggleCurrentSlideHidden() {
        guard let slide = currentSlide else { return }
        editing.setHidden(!slide.hidden, slide: index)
    }

    private var editorBlockContext: BlockContext {
        BlockContext(results: resultsStore.results, slotLabels: document.project.sources.mapValues(\.label))
    }

    /// Takes over results that were stopped but had not reached the file before a crash.
    private func recoverResults() {
        if resultsStore.load(project: document.project, fileURL: fileURL) {
            statusMessage = "Timer-Ergebnisse aus der Sicherung wiederhergestellt."
        }
    }

    private func importBlocks(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            var project = document.project
            let count = try BlockImport.decode(data).apply(to: &project)
            document.project = project
            importError = ""
            statusMessage = "\(count) Bausteine aus «\(url.lastPathComponent)» übernommen."
        } catch {
            statusMessage = ""
            importError = error.localizedDescription
        }
    }

    /// Speaker notes for the current slide. A separate text field, so arrow keys do not change slides here.
    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notizen").font(.caption).foregroundStyle(.secondary)
            TextEditor(
                text: Binding(
                    get: { currentSlide?.notes ?? "" },
                    set: { if slides.indices.contains(index) { document.project.slides[index].notes = $0 } }
                )
            )
            .font(.body)
            .scrollContentBackground(.hidden)
            .overlay(alignment: .topLeading) {
                if currentSlide?.notes.isEmpty ?? true {
                    Text("Sprechernotizen zu dieser Folie …")
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
            .disabled(currentSlide == nil || !canEdit)
        }
        .frame(height: 110)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // Yet another view, because only one fileImporter per view works.
        .fileImporter(
            isPresented: Binding(get: { replacingSlide != nil }, set: { if !$0 { replacingSlide = nil } }),
            allowedContentTypes: [.svg]
        ) { result in
            if let target = replacingSlide { replaceSlide(at: target, with: result) }
            replacingSlide = nil
        }
    }

    /// Swaps only the SVG; notes, hidden flag and blocks stay, because they belong to the slide, not the file.
    private func replaceSlide(at target: Int, with result: Result<URL, Error>) {
        guard case .success(let url) = result, slides.indices.contains(target) else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), String(decoding: data.prefix(4096), as: UTF8.self).contains("<svg")
        else {
            statusMessage = ""
            importError = "«\(url.lastPathComponent)» ist keine SVG-Datei."
            return
        }
        document.assets[slides[target].file] = data
        presentation?.controller.replaceSlides(slides, assets: document.assets)
        index = target
        importError = ""
        statusMessage = "Folie \(target + 1) durch «\(url.lastPathComponent)» ersetzt."
    }

    /// Starts presenting from the current slide.
    private func startPresentation() {
        guard !slides.isEmpty, presentation == nil else { return }
        selectedBlockID = nil
        let controller = PresentationController(
            project: document.project, results: resultsStore.results, assets: document.assets, startIndex: index,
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

    /// Imports several SVGs or a folder, ordered by file name.
    private func importSlides(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        var found: [(name: String, data: Data)] = []
        let fileManager = FileManager.default

        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            let files =
                isDirectory
                ? ((try? fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [])
                : [url]
            for file in files where file.pathExtension.lowercased() == "svg" {
                if let data = try? Data(contentsOf: file) {
                    found.append((file.lastPathComponent, data))
                }
            }
        }

        guard !found.isEmpty else {
            importError = "Keine SVG-Dateien gefunden."
            return
        }
        importError = ""
        let firstNew = slides.count
        for item in found.sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
            var path = "slides/\(item.name)"
            var suffix = 2
            while document.assets[path] != nil {
                path = "slides/\(suffix)-\(item.name)"
                suffix += 1
            }
            document.assets[path] = item.data
            document.project.slides.append(Slide(id: UUID().uuidString, file: path))
        }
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
    /// nil without a selected block or while presenting.
    let duplicateBlock: (() -> Void)?
    let deleteBlock: (() -> Void)?

    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && (a.replaceSlide == nil) == (b.replaceSlide == nil)
            && (a.importBlocks == nil) == (b.importBlocks == nil)
            && (a.toggleSlideHidden == nil) == (b.toggleSlideHidden == nil)
            && a.currentSlideHidden == b.currentSlideHidden
            && (a.duplicateBlock == nil) == (b.duplicateBlock == nil)
            && (a.deleteBlock == nil) == (b.deleteBlock == nil)
    }
}

/// Compared by window id so SwiftUI does not rebuild the menus on every change.
struct PresentationStarter: Equatable {
    let id: UUID
    let run: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}
