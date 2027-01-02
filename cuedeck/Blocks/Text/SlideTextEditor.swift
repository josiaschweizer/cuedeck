import SwiftUI

/// Edits a text block where it stands on the slide.
struct SlideTextEditor: NSViewRepresentable {
    let block: Block
    let session: TextEditingSession
    let onEnd: () -> Void

    func makeNSView(context: Context) -> ScaledTextContainer {
        let view = ScaledTextContainer()
        let textView = view.textView
        textView.session = session
        textView.onEscape = onEnd
        session.textView = textView
        load(into: textView)
        let length = (textView.string as NSString).length
        textView.setSelectedRange(
            session.selectsAll ? NSRange(location: 0, length: length) : NSRange(location: length, length: 0))
        return view
    }

    func updateNSView(_ view: ScaledTextContainer, context: Context) {
        view.textView.onEscape = onEnd
        let style = block[TextProperties.self].style
        if view.textView.style != style { view.textView.setBlockStyle(style) }
        // Undo and other windows can change the text meanwhile.
        if RichText(markup: block[TextProperties.self].text ?? "") != session.saved {
            let selection = view.textView.selectedRange()
            load(into: view.textView)
            let length = (view.textView.string as NSString).length
            view.textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        }
        view.blockSize = CGSize(
            width: block.w / 100 * BlockFrame.slideSize.width, height: block.h / 100 * BlockFrame.slideSize.height)
    }

    private func load(into textView: RichTextView) {
        let text = RichText(markup: block[TextProperties.self].text ?? "")
        session.didLoad(text)
        textView.setBlockStyle(block[TextProperties.self].style)
        textView.content = text
    }
}

/// Shows the text view in slide pixels at the size of the stage.
final class ScaledTextContainer: NSView {
    let textView = RichTextView.make()
    var blockSize = CGSize(width: 1, height: 1) { didSet { needsLayout = true } }

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        addSubview(textView)
        clipsToBounds = false
        NotificationCenter.default.addObserver(
            self, selector: #selector(textChanged), name: NSText.didChangeNotification, object: textView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        // The click that started editing must be over, or it would take the focus back.
        Task { window.makeFirstResponder(textView) }
    }

    @objc private func textChanged() { needsLayout = true }

    override func layout() {
        super.layout()
        guard frame.width > 0, blockSize.width > 0 else { return }
        let scale = frame.width / blockSize.width
        setBoundsSize(CGSize(width: blockSize.width, height: frame.height / scale))
        textView.setFrameSize(CGSize(width: blockSize.width, height: max(blockSize.height, 1)))
        let height = textView.textHeight
        let top = TextLayout.top(of: textView.style, textHeight: height, height: blockSize.height)
        textView.frame = CGRect(x: 0, y: top, width: blockSize.width, height: height)
    }
}
