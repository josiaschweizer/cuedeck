import Foundation

/// Bold and italic parts of speaker notes, written as Markdown like in Figma. The rules are the same as in
/// `notes-text.tsx` and `notes-markup.ts` of the web version. Ranges are UTF-16 based, as AppKit's text system needs.
nonisolated struct NotesMarkup {
    enum Style: Int {
        case italic = 1
        case bold = 2

        /// The characters before and after the text; the raw value is their number.
        var marker: String { String(repeating: "*", count: rawValue) }
    }

    struct Change: Equatable {
        /// The part to replace.
        var range: NSRange
        var text: String
        var selection: NSRange
    }

    private(set) var bold: [NSRange] = []
    private(set) var italic: [NSRange] = []
    /// Asterisks and backslashes that are not part of the text itself.
    private(set) var markers: [NSRange] = []

    private static let pattern = try? NSRegularExpression(
        pattern: #"\*\*(?=\S)([\s\S]*?\S)\*\*(?!\*)|\*(?=[^\s*])([\s\S]*?[^\s*])\*(?!\*)|\\([\\*_\[\]()#+.!`~>-])"#)

    init(_ notes: String) {
        find(in: notes as NSString, range: NSRange(location: 0, length: (notes as NSString).length))
    }

    /// Puts the markers of `style` around the selection, or removes them if they are already there.
    static func toggle(_ style: Style, in notes: String, selection: NSRange) -> Change {
        let text = notes as NSString
        var start = selection.location
        var end = NSMaxRange(selection)
        // Markdown does not allow spaces right inside the markers.
        while start < end, isSpace(text.character(at: start)) { start += 1 }
        while end > start, isSpace(text.character(at: end - 1)) { end -= 1 }
        let inner = text.substring(with: NSRange(location: start, length: end - start))

        var before = 0
        while start - before > 0, text.character(at: start - before - 1) == asterisk { before += 1 }
        var after = 0
        while end + after < text.length, text.character(at: end + after) == asterisk { after += 1 }
        let asterisks = min(before, after)
        let size = style.rawValue
        // One asterisk is italic, two are bold, three are both.
        let isSet = style == .bold ? asterisks >= 2 : asterisks % 2 == 1
        if isSet {
            return Change(
                range: NSRange(location: start - size, length: end - start + 2 * size), text: inner,
                selection: NSRange(location: start - size, length: end - start))
        }
        return Change(
            range: NSRange(location: start, length: end - start), text: style.marker + inner + style.marker,
            selection: NSRange(location: start + size, length: end - start))
    }

    private static let asterisk = unichar(UInt8(ascii: "*"))

    private static func isSpace(_ character: unichar) -> Bool {
        Unicode.Scalar(character).map(CharacterSet.whitespacesAndNewlines.contains) ?? false
    }

    private mutating func find(in text: NSString, range: NSRange) {
        for match in Self.pattern?.matches(in: text as String, range: range) ?? [] {
            let whole = match.range
            if match.range(at: 3).location != NSNotFound {
                markers.append(NSRange(location: whole.location, length: 1))
                continue
            }
            let isBold = match.range(at: 1).location != NSNotFound
            let inner = match.range(at: isBold ? 1 : 2)
            markers.append(NSRange(location: whole.location, length: inner.location - whole.location))
            markers.append(NSRange(location: NSMaxRange(inner), length: NSMaxRange(whole) - NSMaxRange(inner)))
            if isBold { bold.append(inner) } else { italic.append(inner) }
            find(in: text, range: inner)
        }
    }
}
