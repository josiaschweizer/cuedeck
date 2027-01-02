import SwiftUI

/// Everything the user can do in a document window. Commands, the slide, the inspector and the slide list all act
/// through this.
struct EditorActions {
    let state: EditorState
    let document: Binding<CuedeckDocument>
    let fileURL: URL?
    let undoManager: UndoManager?
    let openWindow: OpenWindowAction

    var project: ProjectModel { document.wrappedValue.project }
    var slides: [Slide] { project.slides }
    var slide: Slide? { slides.indices.contains(state.index) ? slides[state.index] : nil }
    var title: String { fileURL?.deletingPathExtension().lastPathComponent ?? "Unbenannt" }
    var editor: ProjectEditor {
        ProjectEditor(document: document, undoManager: undoManager, isEditable: state.canEdit)
    }
    var editing: SlideEditing { SlideEditing(editor: editor, slideIndex: state.index) }

    // MARK: - Slides

    func step(_ delta: Int) { show(state.index + delta) }

    func show(_ index: Int) {
        guard !slides.isEmpty else { return }
        state.index = min(max(index, 0), slides.count - 1)
    }

    func addSlide() {
        state.index = editing.addSlide()
        state.focusSlide()
    }

    func duplicateSlide() {
        guard slide != nil else { return }
        state.index = editing.duplicateSlide(at: state.index)
    }

    func deleteSlide() {
        guard slide != nil else { return }
        editing.deleteSlide(at: state.index)
    }

    func toggleSlideHidden() {
        guard let slide else { return }
        editing.setHidden(!slide.hidden, slide: state.index)
    }

    // MARK: - Blocks

    /// What a click on a tool does: the next click or drag on the slide creates the block. Blocks made from a file
    /// ask for it at once.
    func pickTool(_ presetID: String) {
        guard state.isEditable, slide != nil, let preset = BlockRegistry.preset(presetID) else { return }
        state.lastPresets[preset.group] = presetID
        state.selection.ids = []
        state.focusSlide()
        if preset.needsFile {
            state.tool = nil
            state.pickFiles(for: .newContent)
        } else {
            state.tool = presetID
        }
    }

    /// Adds a block and selects it. Some types start editing it at once, e.g. text.
    func insert(_ presetID: String, at placement: SlideEditing.Placement = .center(CGPoint(x: 50, y: 50))) {
        state.tool = nil
        state.focusSlide()
        if BlockRegistry.preset(presetID)?.needsFile == true { return state.pickFiles(for: .newContent) }
        let editing = editing
        guard let id = editing.add(presetID, at: placement), let block = editing.blocks.first(where: { $0.id == id })
        else { return }
        state.selection.ids = [id]
        if BlockRegistry.definition(for: block)?.editsNewBlocks == true {
            state.selection.beginEditing(block, isNew: true, in: editing)
        }
    }

    func duplicateBlocks() { state.selection.ids = editing.duplicate(state.selection.ids) }

    func deleteBlocks() { editing.delete(state.selection.ids) }

    func arrange(_ arrangement: BlockArrangement) { editing.arrange(state.selection.ids, arrangement) }

    func copySelection(andDelete deletes: Bool = false) -> [NSItemProvider] {
        let blocks = editing.blocks.filter { state.selection.ids.contains($0.id) }
        guard !blocks.isEmpty, !deletes || state.isEditable else { return [] }
        let content = BlockClipboard(blocks, on: slide, from: document.wrappedValue)
        if deletes { deleteBlocks() }
        return [content.itemProvider]
    }

    /// Blocks, or whatever a block type can use, e.g. pictures or text.
    func paste() {
        guard state.isEditable, slide != nil else { return }
        let pasteboard = NSPasteboard.general
        if let content = BlockClipboard.read(from: pasteboard) {
            state.selection.ids = editing.paste(content)
            return
        }
        let contents = BlockRegistry.contents(of: pasteboard)
        if !contents.isEmpty { state.selection.ids = editing.add(contents) }
    }

    // MARK: - Animations

    func addAnimation(_ preset: AnimationPreset) {
        let selection = state.selection
        state.mode = .animation
        guard let id = editing.addAnimation(preset, to: selection.ids) else { return }
        if selection.ids.count == 1 { selection.select(editing.animations.first { $0.id == id }) }
    }

    func toggleAnimationPreview() {
        if state.preview.isRunning { return state.preview.stop() }
        state.stopPreviews()
        state.selection.endEditing()
        state.preview.play(editing.timeline)
    }

    func play(_ step: SlideAnimation) {
        state.stopPreviews()
        state.preview.play(editing.timeline, only: step.id)
    }

    /// The slide that comes before this one when presenting; hidden ones are skipped.
    var previousSlideIndex: Int? {
        slides[..<min(state.index, slides.count)].lastIndex { !$0.hidden }
    }

    func toggleTransitionPreview() {
        if state.transitionPreview.isRunning { return state.transitionPreview.stop() }
        guard let previousSlideIndex else { return }
        state.stopPreviews()
        state.transitionPreview.play(document.wrappedValue, from: previousSlideIndex, to: state.index)
    }

    // MARK: - Presenting

    /// Starts presenting from the current slide.
    func startPresentation() {
        guard !slides.isEmpty, state.presentation == nil else { return }
        state.selection.ids = []
        state.tool = nil
        let controller = PresentationController(
            document: document.wrappedValue, results: state.results.results, startIndex: state.index,
            keyBindings: KeyBindingStore.shared.bindings)
        controller.timers.onResultsChanged = { [state, fileURL] in state.results.store($0, fileURL: fileURL) }
        let session = PresentationSession(controller: controller) { [state] lastIndex in
            state.index = lastIndex
            state.presentation = nil
            state.focusSlide()
        }
        state.presentation = session
        session.start()
    }

    func resetResults() { state.results.clear(timers: project.timers.keys, fileURL: fileURL) }

    // MARK: - Files

    func takeFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        switch state.filePurpose {
        case .slides: importSlides(urls)
        case .blocks: importBlocks(url)
        case .newContent: addFiles(urls)
        case .replacedContent: replaceContent(url)
        case .slidePicture(let index): replaceSlide(at: index, with: url)
        }
    }

    /// Imports several pictures or a folder, ordered by file name.
    private func importSlides(_ urls: [URL]) {
        let files = SlideFile.read(urls)
        guard !files.isEmpty else { return state.fail("Keine SVG- oder PNG-Dateien gefunden.") }
        let firstNew = slides.count
        var updated = document.wrappedValue
        for file in files { updated.append(file) }
        document.wrappedValue = updated
        state.report("")
        state.index = firstNew
        state.focusSlide()
    }

    private func importBlocks(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            var changed = project
            let count = try BlockImport.decode(data).apply(to: &changed)
            changed.updateBlocks(since: project)
            document.wrappedValue.project = changed
            state.report("\(count) Bausteine aus «\(url.lastPathComponent)» übernommen.")
        } catch {
            state.fail(error.localizedDescription)
        }
    }

    private func addFiles(_ urls: [URL]) {
        let contents = urls.compactMap { BlockRegistry.content(ofFile: $0) }
        if contents.count < urls.count { state.fail("Nicht jede Datei lässt sich verwenden.") }
        if !contents.isEmpty { state.selection.ids = editing.add(contents) }
        state.focusSlide()
    }

    private func replaceContent(_ url: URL) {
        guard let id = state.selection.single else { return }
        guard let content = BlockRegistry.content(ofFile: url) else {
            return state.fail("«\(url.lastPathComponent)» lässt sich nicht verwenden.")
        }
        editing.replaceContent(of: id, with: content)
    }

    private func replaceSlide(at index: Int, with url: URL) {
        guard slides.indices.contains(index) else { return }
        guard let file = SlideFile.read([url]).first else {
            return state.fail("«\(url.lastPathComponent)» ist keine SVG- oder PNG-Datei.")
        }
        document.wrappedValue.replacePicture(at: index, with: file)
        state.presentation?.controller.replaceSlides(of: document.wrappedValue)
        state.index = index
        state.report("Folie \(index + 1) durch «\(url.lastPathComponent)» ersetzt.")
    }

    // MARK: - Online

    /// Puts a copy of a normal file into the account.
    func uploadCopy() async {
        state.isUploading = true
        defer { state.isUploading = false }
        state.report("Wird hochgeladen …")
        do {
            _ = try await OnlineDecks().create(name: title, document: document.wrappedValue)
            state.report("Hochgeladen. Öffne die Kopie im Startfenster.")
            openWindow(id: StartWindow.id)
        } catch {
            state.fail(OnlineError.text(for: error))
        }
    }

    // MARK: - Keys

    /// Single keys pick a tool. Arrow keys move the selected block (⇧ in larger steps), otherwise they change slides.
    func handleKey(_ press: KeyPress) -> KeyPress.Result {
        // The slide gets keys before the text view on it.
        guard !state.selection.isTyping, !state.isSearching else { return .ignored }
        if state.isEditable, pickTool(for: press) { return .handled }
        if let tool = state.tool {
            switch press.key {
            case .escape: state.tool = nil
            case .return: insert(tool)
            default: return navigationKey(press)
            }
            return .handled
        }
        let selection = state.selection
        guard !selection.ids.isEmpty, state.isEditable else { return navigationKey(press) }
        let distance = press.modifiers.contains(.shift) ? 10.0 : 1.0
        switch press.key {
        case .leftArrow: editing.nudge(selection.ids, dx: -distance, dy: 0)
        case .rightArrow: editing.nudge(selection.ids, dx: distance, dy: 0)
        case .upArrow: editing.nudge(selection.ids, dx: 0, dy: -distance)
        case .downArrow: editing.nudge(selection.ids, dx: 0, dy: distance)
        // ⌫ arrives as U+007F, while `.delete` stands for U+0008.
        case .delete, .deleteForward, "\u{7F}": deleteBlocks()
        case .return: return editSelectedBlock()
        case .escape:
            if selection.mode != nil { selection.endEditing() } else { selection.ids = [] }
        default: return navigationKey(press)
        }
        return .handled
    }

    private func pickTool(for press: KeyPress) -> Bool {
        guard press.phase == .down else { return false }
        if EditorCommands.selectionKey.matches(press) {
            state.tool = nil
            return true
        }
        guard let preset = BlockRegistry.presets.first(where: { $0.key?.matches(press) == true }) else { return false }
        pickTool(preset.id)
        return true
    }

    private func navigationKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.subtracting([.shift, .numericPad]).isEmpty else { return .ignored }
        switch press.key {
        case .leftArrow, .upArrow, .pageUp: step(-1)
        case .rightArrow, .downArrow, .pageDown, .space: step(1)
        default: return .ignored
        }
        return .handled
    }

    private func editSelectedBlock() -> KeyPress.Result {
        guard let block = editing.blocks.first(where: { $0.id == state.selection.single }),
            state.selection.beginEditing(block, in: editing)
        else { return .ignored }
        return .handled
    }
}
