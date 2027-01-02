import AppKit

/// The text view for a text block. Works in slide pixels; its parent view scales it. Styles are kept in own attributes,
/// from which fonts and colors are derived, so that a change of the block's style applies to all of its text.
final class RichTextView: DocumentTextView {
    private static let boldKey = NSAttributedString.Key("cuedeckBold")
    private static let italicKey = NSAttributedString.Key("cuedeckItalic")
    private static let colorKey = NSAttributedString.Key("cuedeckColor")
    private static let bullet = "•\t"

    var session: TextEditingSession?
    var onEscape: () -> Void = {}
    private var metrics = TextLayout.Metrics(TextStyle())
    private var typedStyle = RichText.Style()

    static func make() -> RichTextView {
        let view = RichTextView(usingTextLayoutManager: false)
        view.isRichText = true
        view.importsGraphics = false
        view.usesFontPanel = false
        view.usesRuler = false
        view.drawsBackground = false
        // The document already turns every change into an undo step.
        view.allowsUndo = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.setAccessibilityLabel("Text auf der Folie")
        return view
    }

    // MARK: - Content

    var content: RichText {
        get {
            guard let textStorage else { return RichText(paragraphs: []) }
            let all = textStorage.string as NSString
            let paragraphs = ranges(ofParagraphsIn: all).map { range in
                let isBullet = all.substring(with: range).hasPrefix(Self.bullet)
                let skipped = isBullet ? (Self.bullet as NSString).length : 0
                let part = NSRange(location: range.location + skipped, length: range.length - skipped)
                var runs: [RichText.Run] = []
                textStorage.enumerateAttributes(in: part) { attributes, range, _ in
                    runs.append(RichText.Run(text: all.substring(with: range), style: Self.style(in: attributes)))
                }
                return RichText.Paragraph(isBullet: isBullet, runs: RichText.merged(runs))
            }
            return RichText(paragraphs: paragraphs)
        }
        set {
            let text = NSMutableAttributedString()
            for (index, paragraph) in newValue.paragraphs.enumerated() {
                if index > 0 { text.append(NSAttributedString(string: "\n")) }
                if paragraph.isBullet { text.append(NSAttributedString(string: Self.bullet)) }
                for run in paragraph.runs {
                    text.append(NSAttributedString(string: run.text, attributes: Self.attributes(for: run.style)))
                }
            }
            textStorage?.setAttributedString(text)
            applyStyles()
        }
    }

    func setBlockStyle(_ style: TextStyle) {
        metrics = TextLayout.Metrics(style)
        insertionPointColor = metrics.color(RichText.Style())
        applyStyles()
    }

    var style: TextStyle { metrics.style }

    private func ranges(ofParagraphsIn text: NSString) -> [NSRange] {
        var result: [NSRange] = []
        var start = 0
        while true {
            let rest = NSRange(location: start, length: text.length - start)
            let end = text.range(of: "\n", range: rest).location
            guard end != NSNotFound else { return result + [rest] }
            result.append(NSRange(location: start, length: end - start))
            start = end + 1
        }
    }

    private static func style(in attributes: [NSAttributedString.Key: Any]) -> RichText.Style {
        RichText.Style(
            isBold: attributes[boldKey] != nil, isItalic: attributes[italicKey] != nil,
            color: attributes[colorKey] as? String)
    }

    private static func attributes(for style: RichText.Style) -> [NSAttributedString.Key: Any] {
        var result: [NSAttributedString.Key: Any] = [:]
        if style.isBold { result[boldKey] = true }
        if style.isItalic { result[italicKey] = true }
        result[colorKey] = style.color
        return result
    }

    private func shownAttributes(for style: RichText.Style, isBullet: Bool) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = metrics.lineHeight
        paragraph.maximumLineHeight = metrics.lineHeight
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.alignment =
            switch metrics.style.align {
            case "center": .center
            case "right": .right
            default: .left
            }
        if isBullet {
            paragraph.headIndent = metrics.indent
            paragraph.tabStops = [NSTextTab(textAlignment: .left, location: metrics.indent)]
        }
        var result = Self.attributes(for: style).merging([
            .font: metrics.font(style), .foregroundColor: metrics.color(style), .paragraphStyle: paragraph,
            .baselineOffset: metrics.baselineOffset,
        ]) { $1 }
        // A spacing of 0 would turn off the font's own kerning.
        if metrics.kerning != 0 { result[.kern] = metrics.kerning }
        return result
    }

    private func applyStyles() {
        // Changing attributes would end the input of accents and the like.
        guard let textStorage, !hasMarkedText() else { return }
        let text = textStorage.string as NSString
        textStorage.beginEditing()
        for range in ranges(ofParagraphsIn: text) {
            let isBullet = text.substring(with: range).hasPrefix(Self.bullet)
            let whole = NSRange(location: range.location, length: min(range.length + 1, text.length - range.location))
            textStorage.enumerateAttributes(in: whole) { attributes, part, _ in
                let style = Self.style(in: attributes)
                textStorage.setAttributes(shownAttributes(for: style, isBullet: isBullet), range: part)
            }
            if isBullet {
                let marker = NSRange(location: range.location, length: (Self.bullet as NSString).length)
                textStorage.setAttributes(shownAttributes(for: RichText.Style(), isBullet: true), range: marker)
            }
        }
        textStorage.endEditing()
        updateTypingAttributes()
        needsDisplay = true
    }

    private func updateTypingAttributes() {
        typingAttributes = shownAttributes(for: typedStyle, isBullet: isInBullet)
    }

    /// Height of the text with its current line breaks.
    var textHeight: CGFloat {
        guard let layoutManager, let textContainer else { return metrics.lineHeight }
        layoutManager.ensureLayout(for: textContainer)
        return max(layoutManager.usedRect(for: textContainer).height, metrics.lineHeight)
    }

    // MARK: - Styles of the selection

    private var currentParagraph: NSRange {
        let text = string as NSString
        let location = selectedRange().location
        return ranges(ofParagraphsIn: text).last { $0.location <= location } ?? NSRange(location: 0, length: 0)
    }

    var isInBullet: Bool { (string as NSString).substring(with: currentParagraph).hasPrefix(Self.bullet) }

    var selectedStyle: RichText.Style {
        let range = selectedRange()
        guard range.length > 0, let textStorage else { return typedStyle }
        // The bullet itself has no style.
        let isAtBullet = isInBullet && range.location < currentParagraph.location + 2 && range.length > 2
        let location = isAtBullet ? currentParagraph.location + 2 : range.location
        return Self.style(in: textStorage.attributes(at: location, effectiveRange: nil))
    }

    /// Changes the selected text, or what is typed next.
    func setStyle(_ change: (inout RichText.Style) -> Void) {
        guard let textStorage, selectedRange().length > 0 else {
            change(&typedStyle)
            updateTypingAttributes()
            session?.selectionChanged()
            return
        }
        textStorage.beginEditing()
        textStorage.enumerateAttributes(in: selectedRange()) { attributes, range, _ in
            var style = Self.style(in: attributes)
            change(&style)
            textStorage.setAttributes(Self.attributes(for: style), range: range)
        }
        textStorage.endEditing()
        applyStyles()
        session?.textChanged()
    }

    /// The first selected letter decides whether the whole selection becomes bold or not.
    func toggleBold() {
        let isBold = !selectedStyle.isBold
        setStyle { $0.isBold = isBold }
    }

    func toggleItalic() {
        let isItalic = !selectedStyle.isItalic
        setStyle { $0.isItalic = isItalic }
    }

    func toggleBullets() {
        let text = string as NSString
        let selection = selectedRange()
        let paragraphs = ranges(ofParagraphsIn: text).filter {
            NSMaxRange($0) >= selection.location && $0.location <= NSMaxRange(selection)
        }
        let removes = isInBullet
        for range in paragraphs.reversed() {
            let isBullet = (string as NSString).substring(with: range).hasPrefix(Self.bullet)
            if removes, isBullet {
                textStorage?.deleteCharacters(in: NSRange(location: range.location, length: 2))
            } else if !removes, !isBullet {
                textStorage?.insert(NSAttributedString(string: Self.bullet), at: range.location)
            }
        }
        applyStyles()
        if selection.length == 0 {
            setSelectedRange(NSRange(location: max(selection.location + (removes ? -2 : 2), 0), length: 0))
        }
        session?.textChanged()
    }

    // MARK: - Input

    override func didChangeText() {
        super.didChangeText()
        // "- " at the start of a line makes a bullet, as in most editors.
        let paragraph = currentParagraph
        let isDash = (string as NSString).substring(with: paragraph).hasPrefix("- ")
        if isDash, selectedRange().location == paragraph.location + 2 {
            textStorage?.replaceCharacters(
                in: NSRange(location: paragraph.location, length: 2), with: NSAttributedString(string: Self.bullet))
            setSelectedRange(NSRange(location: paragraph.location + 2, length: 0))
        }
        applyStyles()
        session?.textChanged()
    }

    override func setSelectedRanges(
        _ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        guard let textStorage else { return }
        let range = selectedRange()
        if range.length == 0 {
            // New text looks like the letter before it.
            let paragraph = currentParagraph
            let first = paragraph.location + (isInBullet ? 2 : 0)
            let source = range.location > first ? range.location - 1 : range.location
            typedStyle =
                source < textStorage.length && range.location > first
                ? Self.style(in: textStorage.attributes(at: source, effectiveRange: nil)) : RichText.Style()
            updateTypingAttributes()
        } else {
            typedStyle = selectedStyle
            updateTypingAttributes()
        }
        session?.selectionChanged()
    }

    override func insertNewline(_ sender: Any?) {
        guard isInBullet else { return super.insertNewline(sender) }
        let paragraph = currentParagraph
        if paragraph.length == (Self.bullet as NSString).length {
            insertText("", replacementRange: paragraph)
        } else {
            insertText("\n" + Self.bullet, replacementRange: selectedRange())
        }
    }

    override func insertLineBreak(_ sender: Any?) { insertNewline(sender) }

    override func deleteBackward(_ sender: Any?) {
        let paragraph = currentParagraph
        if isInBullet, selectedRange() == NSRange(location: paragraph.location + 2, length: 0) {
            insertText("", replacementRange: NSRange(location: paragraph.location, length: 2))
        } else {
            super.deleteBackward(sender)
        }
    }

    override func insertTab(_ sender: Any?) {}
    override func insertBacktab(_ sender: Any?) {}
    override func cancelOperation(_ sender: Any?) { onEscape() }
    // Would change slides or do nothing useful in a text on the slide.
    override func scrollPageUp(_ sender: Any?) {}
    override func scrollPageDown(_ sender: Any?) {}
    override func pageUp(_ sender: Any?) {}
    override func pageDown(_ sender: Any?) {}
    override func scrollToBeginningOfDocument(_ sender: Any?) {}
    override func scrollToEndOfDocument(_ sender: Any?) {}

    /// Text from elsewhere takes over the style at the cursor.
    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }

    /// The color panel belongs to the color wells in the inspector.
    override func changeColor(_ sender: Any?) {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // ⌘S, ⌘Z and the others act on the document.
        session?.save()
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard window?.firstResponder === self, modifiers == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "b": toggleBold()
        case "i": toggleItalic()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        session?.save()
        return true
    }
}
