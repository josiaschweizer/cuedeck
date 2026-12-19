import SwiftUI
import UniformTypeIdentifiers

/// Main window of a project: slide list on the left, current slide with speaker notes on the right.
/// Arrow keys and space change slides while the slide area has focus.
struct DocumentView: View {
    @Binding var document: CuedeckDocument
    let fileURL: URL?
    @Environment(\.openWindow) private var openWindow
    @State private var index = 0
    @State private var presentation: PresentationSession?
    @State private var windowID = UUID()
    @State private var importing = false
    @State private var importError = ""
    @State private var statusMessage = ""
    @State private var importingBlocks = false
    @State private var replacingSlide: Int?
    @State private var confirmingResultsReset = false
    @FocusState private var canvasFocused: Bool

    private var slides: [Slide] { document.project.slides }
    private var currentSlide: Slide? { slides.indices.contains(index) ? slides[index] : nil }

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
                    }
                    .tag(i)
                    .contextMenu {
                        Button("Folie ersetzen …") { replacingSlide = i }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    if let slide = currentSlide {
                        SlideStage(
                            deck: slides.map { document.assets[$0.file] }, index: index,
                            blocks: slide.blocks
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
                .onKeyPress(keys: [.leftArrow, .upArrow, .pageUp]) { _ in
                    step(-1)
                    return .handled
                }
                .onKeyPress(keys: [.rightArrow, .downArrow, .pageDown, .space]) { _ in
                    step(1)
                    return .handled
                }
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
                    Text("← → blättern").foregroundStyle(.secondary)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            // Separate view from the slide importer: two fileImporters on one view do not both work.
            .fileImporter(isPresented: $importingBlocks, allowedContentTypes: [.json]) { result in
                importBlocks(result)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Zurück", systemImage: "chevron.left") { step(-1) }
                    .disabled(index <= 0)
                Button("Weiter", systemImage: "chevron.right") { step(1) }
                    .disabled(index >= slides.count - 1)
                Button("Präsentieren", systemImage: "play.rectangle.fill") { startPresentation() }
                    .help("Präsentation ab aktueller Folie starten (⌘↩)")
                    .disabled(slides.isEmpty || presentation != nil)
                Button("Folien importieren", systemImage: "plus.rectangle.on.rectangle") { importing = true }
                Button("Prototyp-Labor", systemImage: "flask") { openWindow(id: "lab") }
            }
        }
        .fileImporter(
            isPresented: $importing, allowedContentTypes: [.svg, .folder],
            allowsMultipleSelection: true
        ) { result in
            importSlides(result)
        }
        .onAppear {
            canvasFocused = true
            recoverResults()
        }
        .onChange(of: document.project.slides) { _, newSlides in
            presentation?.controller.replaceSlides(newSlides, assets: document.assets)
        }
        .onChange(of: document.project) { _, project in
            presentation?.controller.replaceProject(project)
        }
        .confirmationDialog("Ergebnisse zurücksetzen?", isPresented: $confirmingResultsReset) {
            Button("Zurücksetzen", role: .destructive) { storeResults(document.project.clearedResults) }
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
                importBlocks: { importingBlocks = true },
                replaceSlide: slides.indices.contains(index) ? { replacingSlide = index } : nil))
    }

    private var editorBlockContext: BlockContext {
        BlockContext(results: document.project.results, slotLabels: document.project.sources.mapValues(\.label))
    }

    /// Writes the journal before touching the document: it is the copy that survives a crash.
    private func storeResults(_ results: [String: Double?]) {
        guard results != document.project.results else { return }
        let revision = document.project.resultsRevision + 1
        ResultsJournal.save(
            ResultsJournal.Record(
                projectId: document.project.projectId, revision: revision, results: results,
                filePath: fileURL?.path, savedAt: .now))
        document.project.results = results
        document.project.resultsRevision = revision
        DocumentAutosave.request(for: fileURL)
    }

    /// Takes over results that were stopped but had not reached the file before a crash.
    private func recoverResults() {
        guard let record = ResultsJournal.load(projectId: document.project.projectId, fileURL: fileURL),
            record.revision > document.project.resultsRevision,
            record.results != document.project.results
        else { return }
        document.project.projectId = record.projectId
        document.project.results = record.results
        document.project.resultsRevision = record.revision
        statusMessage = "Timer-Ergebnisse aus der Sicherung wiederhergestellt."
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
            .disabled(currentSlide == nil)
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
        let controller = PresentationController(project: document.project, assets: document.assets, startIndex: index)
        controller.timers.onResultsChanged = { storeResults($0) }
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
    let importBlocks: () -> Void
    /// nil when there is no slide to replace.
    let replaceSlide: (() -> Void)?
    static func == (a: Self, b: Self) -> Bool { a.id == b.id && (a.replaceSlide == nil) == (b.replaceSlide == nil) }
}

/// Compared by window id so SwiftUI does not rebuild the menus on every change.
struct PresentationStarter: Equatable {
    let id: UUID
    let run: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}
