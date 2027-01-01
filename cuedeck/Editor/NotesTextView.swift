import SwiftUI

/// Editable speaker notes with bold and italic text. The text keeps its Markdown characters; they are visible only
/// while the notes are being edited.
struct NotesTextView: NSViewRepresentable {
    let slideID: String
    let text: String
    let isEditable: Bool
    /// Gets the id of the slide too, because the last change can arrive after another slide was selected.
    let onChange: (_ slideID: String, _ notes: String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = MarkdownTextView(usingTextLayoutManager: false)
        textView.delegate = context.coordinator
        textView.isRichText = false
        // The document already turns every change into an undo step.
        textView.allowsUndo = false
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.setAccessibilityLabel("Notizen")

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? MarkdownTextView else { return }
        context.coordinator.onChange = onChange
        textView.isEditable = isEditable
        let isNewSlide = context.coordinator.slideID != slideID
        // While typing, the document still has the text from before.
        guard isNewSlide || text != context.coordinator.savedText else { return }
        if isNewSlide, let unsaved = context.coordinator.takeUnsaved() {
            // The document must not change while SwiftUI updates the view.
            Task { onChange(unsaved.slideID, unsaved.notes) }
        }
        context.coordinator.show(text, of: slideID)
        guard isNewSlide || textView.string != text else { return }
        let selection = textView.selectedRange()
        textView.string = text
        let length = (text as NSString).length
        textView.setSelectedRange(NSRange(location: isNewSlide ? 0 : min(selection.location, length), length: 0))
        textView.applyStyles()
        if isNewSlide { textView.scroll(.zero) }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) { coordinator.stop() }

    /// Writes to the document in short pauses instead of on every letter, because every write is one undo step.
    final class Coordinator: NSObject, NSTextViewDelegate {
        private(set) var slideID: String?
        private(set) var savedText = ""
        var onChange: (String, String) -> Void
        private var unsaved: (notes: String, since: Date)?
        private var pause: Task<Void, Never>?
        private var clickMonitor: Any?

        init(onChange: @escaping (String, String) -> Void) {
            self.onChange = onChange
            super.init()
            NotificationCenter.default.addObserver(
                self, selector: #selector(save), name: NSMenu.didBeginTrackingNotification, object: nil)
            // Buttons, the one that closes the window too, do not take the focus away from the notes.
            clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                self?.save()
                return event
            }
        }

        func stop() {
            save()
            if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
            clickMonitor = nil
        }

        func show(_ text: String, of slideID: String) {
            self.slideID = slideID
            savedText = text
            _ = takeUnsaved()
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? MarkdownTextView else { return }
            textView.applyStyles()
            let start = unsaved?.since ?? .now
            unsaved = (textView.string, start)
            pause?.cancel()
            // Someone who types without a pause still gets saved.
            guard start.timeIntervalSinceNow > -3 else { return save() }
            pause = Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.6))
                if !Task.isCancelled { self?.save() }
            }
        }

        @objc func save() {
            guard let (slideID, notes) = takeUnsaved(), notes != savedText else { return }
            savedText = notes
            onChange(slideID, notes)
        }

        func takeUnsaved() -> (slideID: String, notes: String)? {
            pause?.cancel()
            defer { unsaved = nil }
            guard let slideID, let unsaved else { return nil }
            return (slideID, unsaved.notes)
        }
    }
}

final class MarkdownTextView: NSTextView {
    private var isHandlingClick = false
    private var showsMarkers = false

    /// Without its own undo a text view has no undo manager, and ⌘Z would do nothing here.
    override var undoManager: UndoManager? { window?.windowController?.document?.undoManager ?? window?.undoManager }

    func applyStyles() {
        // Changing attributes would end the input of accents and the like.
        guard let textStorage, !hasMarkedText() else { return }
        let base: [NSAttributedString.Key: Any] = [.font: font(), .foregroundColor: NSColor.labelColor]
        let markup = NotesMarkup(string)
        textStorage.beginEditing()
        textStorage.setAttributes(base, range: NSRange(location: 0, length: textStorage.length))
        for range in markup.bold { textStorage.addAttribute(.font, value: font(.bold), range: range) }
        for range in markup.italic {
            let isBold = markup.bold.contains { NSIntersectionRange($0, range).length == range.length }
            textStorage.addAttribute(.font, value: font(isBold ? [.bold, .italic] : .italic), range: range)
        }
        for range in markup.bold {
            for inner in markup.italic where NSIntersectionRange(inner, range).length == range.length {
                textStorage.addAttribute(.font, value: font([.bold, .italic]), range: range)
            }
        }
        let markerStyle: [NSAttributedString.Key: Any] =
            showsMarkers
            ? [.foregroundColor: NSColor.tertiaryLabelColor]
            // Practically no width, so the characters stay in the text and clicks still hit the right place.
            : [.foregroundColor: NSColor.clear, .font: NSFont.systemFont(ofSize: 0.01)]
        for range in markup.markers { textStorage.addAttributes(markerStyle, range: range) }
        textStorage.endEditing()
        typingAttributes = base
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        if !isHandlingClick { setShowsMarkers(true) }
        return true
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        setShowsMarkers(false)
        save()
        return true
    }

    /// The markers appear after the click; before, they would move the text under the pointer.
    override func mouseDown(with event: NSEvent) {
        isHandlingClick = true
        super.mouseDown(with: event)
        isHandlingClick = false
        if window?.firstResponder === self { setShowsMarkers(true) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // ⌘S, ⌘Z and the others act on the document.
        save()
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard isEditable, window?.firstResponder === self, modifiers == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "b": toggle(.bold)
        case "i": toggle(.italic)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    func toggle(_ style: NotesMarkup.Style) {
        save()
        let change = NotesMarkup.toggle(style, in: string, selection: selectedRange())
        insertText(change.text, replacementRange: change.range)
        setSelectedRange(change.selection)
        save()
    }

    private func save() { (delegate as? NotesTextView.Coordinator)?.save() }

    private func setShowsMarkers(_ isShown: Bool) {
        guard showsMarkers != (isShown && isEditable) else { return }
        showsMarkers = isShown && isEditable
        applyStyles()
    }

    private func font(_ traits: NSFontDescriptor.SymbolicTraits = []) -> NSFont {
        let font = NSFont.preferredFont(forTextStyle: .body)
        return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: font.pointSize) ?? font
    }
}
