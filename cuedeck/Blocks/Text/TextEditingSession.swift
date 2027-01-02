import SwiftUI

/// Editing one text block on the slide. Connects the text view with the inspector and writes to the document.
@Observable
final class TextEditingSession: BlockEditMode {
    let replacesBlock = true
    let slideID: String
    let blockID: String
    /// For a new block, so that typing replaces the sample text.
    let selectsAll: Bool
    @ObservationIgnored var editor: ProjectEditor
    @ObservationIgnored weak var textView: RichTextView?
    @ObservationIgnored private(set) var saved = RichText(paragraphs: [])
    @ObservationIgnored private var pause: Task<Void, Never>?

    /// Style of the selected text, for the buttons in the inspector.
    private(set) var style = RichText.Style()
    private(set) var isBullet = false
    private(set) var hasSelectedText = false

    init(slideID: String, blockID: String, selectsAll: Bool, editor: ProjectEditor) {
        self.slideID = slideID
        self.blockID = blockID
        self.selectsAll = selectsAll
        self.editor = editor
    }

    func didLoad(_ text: RichText) { saved = text }

    func selectionChanged() {
        guard let textView else { return }
        let style = textView.selectedStyle
        if self.style != style { self.style = style }
        if isBullet != textView.isInBullet { isBullet = textView.isInBullet }
        let hasSelectedText = textView.selectedRange().length > 0
        if self.hasSelectedText != hasSelectedText { self.hasSelectedText = hasSelectedText }
    }

    /// Writes in short pauses instead of on every letter, because every write is one undo step.
    func textChanged() {
        selectionChanged()
        pause?.cancel()
        pause = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { self?.save() }
        }
    }

    func save() {
        pause?.cancel()
        guard let text = textView?.content, text != saved else { return }
        saved = text
        editor.updateBlock(blockID, onSlideWithID: slideID, "Text ändern") {
            $0[TextProperties.self].text = text.markup
        }
    }

    /// An empty text block would be invisible, so it is removed.
    func end() {
        save()
        if let text = textView?.content, text.plain.allSatisfy(\.isWhitespace) {
            editor.removeBlock(blockID, onSlideWithID: slideID, "Text löschen")
        }
    }

    func overlay(for block: Block, in size: CGSize, onEnd: @escaping () -> Void) -> AnyView {
        let rect = block.frame.rect(in: size)
        return AnyView(
            SlideTextEditor(block: block, session: self, onEnd: onEnd)
                .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                .overlay { Rectangle().stroke(Color.accentColor, lineWidth: 1).allowsHitTesting(false) }
                .position(x: rect.midX, y: rect.midY))
    }

    func inspector() -> AnyView { AnyView(SelectedTextSection(session: self)) }
}
