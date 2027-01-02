import SwiftUI

/// Main window of a project: slide list on the left, the current slide with the floating bar in the middle, and what
/// the mode adds: notes or animation steps below the slide, the inspector on the right.
struct DocumentView: View {
    @Binding var document: CuedeckDocument
    let fileURL: URL?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.newDocument) private var newDocument
    @Environment(\.undoManager) private var undoManager
    @Environment(\.controlActiveState) private var controlActiveState
    @State private var state = EditorState()
    @State private var columnHeight: CGFloat = 0

    private var actions: EditorActions {
        EditorActions(
            state: state, document: $document, fileURL: fileURL, undoManager: undoManager, openWindow: openWindow)
    }

    var body: some View {
        let actions = actions
        let commands = EditorCommands.all(actions, openWindow: openWindow)
        NavigationSplitView {
            SlideListView(
                document: document, results: state.results.results, index: $state.index,
                isEditable: state.isEditable, editing: actions.editing, onActivate: { state.focusSlide() },
                onReplace: { state.pickFiles(for: .slidePicture($0)) }
            )
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                SlideCanvas(actions: actions, commands: commands)
                bottomPane(actions)
                Divider()
                EditorStatusBar(actions: actions)
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                columnHeight = $0
            }
            .inspector(
                isPresented: Binding(
                    get: { state.showsInspector && state.canEdit && state.mode.hasInspector },
                    set: { if state.canEdit, state.mode.hasInspector { state.showsInspector = $0 } })
            ) {
                InspectorView(actions: actions)
                    .inspectorColumnWidth(min: 280, ideal: 320, max: 460)
            }
        }
        .toolbar { toolbar(commands) }
        .modifier(EditorDialogs(actions: actions))
        .modifier(ConflictDialog(saving: state.saving, document: $document))
        .onAppear {
            StartWindow.open = { openWindow(id: StartWindow.id) }
            StartWindow.openNew = { newDocument($0) }
            dismissWindow(id: StartWindow.id)
            openDocument()
            activateDocument()
        }
        .onDisappear {
            state.stopPreviews()
            state.online.stop()
            state.saving.stop()
            ActiveDocument.shared.deactivate(id: state.windowID)
            OpenDecks.shared.close(state.windowID)
            StartWindow.documentClosed()
        }
        .onChange(of: controlActiveState) { _, controlState in
            if controlState == .key { activateDocument() }
        }
        .onChange(of: actions.slide?.id) {
            state.selection.ids = []
            state.stopPreviews()
        }
        .onChange(of: state.isEditable) {
            state.selection.ids = []
            state.tool = nil
            state.stopPreviews()
        }
        .onChange(of: document.assets.keys) { documentChanged() }
        .onChange(of: fileURL) {
            documentChanged()
            activateDocument()
        }
        .onChange(of: state.presentation == nil) { _, isIdle in state.online.isPaused = !isIdle }
        .onChange(of: document.project.slides) { _, newSlides in
            state.index = min(state.index, max(newSlides.count - 1, 0))
            state.presentation?.controller.replaceSlides(of: document)
            state.selection.keep(actions.slide?.blocks ?? [])
            state.stopPreviews()
        }
        .onChange(of: document.project) { _, project in
            state.presentation?.controller.replaceProject(project)
            ActiveDocument.shared.update(id: state.windowID, project: project)
            documentChanged()
        }
        .onChange(of: state.results.results) { _, results in
            state.presentation?.controller.timers.replaceResults(results)
            state.saving.documentChanged(document, fileURL: fileURL)
        }
        .onChange(of: KeyBindingStore.shared.bindings) { _, bindings in
            state.presentation?.controller.replaceKeyBindings(bindings)
        }
        .focusedSceneValue(
            \.editorCommands, EditorCommandSet(windowID: state.windowID, fileURL: fileURL, commands: commands))
    }

    @ViewBuilder
    private func bottomPane(_ actions: EditorActions) -> some View {
        switch state.mode {
        case .simple: notes(actions)
        case .design: if state.showsNotes { notes(actions) }
        case .animation:
            Divider()
            AnimationStepsPane(actions: actions)
        }
    }

    private func notes(_ actions: EditorActions) -> some View {
        NotesPane(slide: actions.slide, isEditable: state.canEdit, availableHeight: columnHeight) { slideID, notes in
            guard let target = actions.slides.firstIndex(where: { $0.id == slideID }) else { return }
            document.project.slides[target].notes = notes
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ commands: [EditorCommand]) -> some ToolbarContent {
        ToolbarItemGroup {
            ForEach(commands.filter { Self.toolbarCommands.contains($0.id) }) { command in
                Button(command.title, systemImage: command.systemImage, action: command.run)
                    .help(command.shortcutText.map { "\(command.title) (\($0))" } ?? command.title)
                    .disabled(!command.isEnabled)
            }
        }
    }

    /// Everything else is in the floating bar, the search and the menus.
    private static let toolbarCommands: Set = [
        "presentation.start", "presentation.share", "presentation.upload", "view.inspector",
    ]

    /// Makes this the document that the settings window and AI apps work on.
    private func activateDocument() {
        let actions = actions
        ActiveDocument.shared.activate(id: state.windowID, title: actions.title, editor: actions.editor)
        OpenDecks.shared.activate(
            OpenDeck(
                id: state.windowID, title: actions.title, fileURL: fileURL, document: $document,
                undoManager: undoManager, isPresenting: { [state] in state.presentation != nil },
                canEdit: { [state] in state.canEdit }, report: { [state] in state.report($0) }))
    }

    private func documentChanged() {
        state.saving.documentChanged(document, fileURL: fileURL)
        state.online.documentChanged($document, fileURL: fileURL, undoManager: undoManager)
    }

    /// Takes over what had not reached the file before a crash, and starts saving and syncing.
    private func openDocument() {
        let start = state.saving.start(document, fileURL: fileURL)
        if start.document.project != document.project {
            document = start.document
            // Undo would bring back the state from before the crash.
            undoManager?.removeAllActions()
        }
        let hasNewerResults = state.results.load(project: start.document.project, fileURL: fileURL)
        if let message = start.message {
            state.report(message)
        } else if hasNewerResults {
            state.report("Timer-Ergebnisse aus der Sicherung wiederhergestellt.")
        }
        state.online.start(
            document: $document, fileURL: fileURL, undoManager: undoManager, saving: state.saving,
            syncData: start.syncData)
    }
}
