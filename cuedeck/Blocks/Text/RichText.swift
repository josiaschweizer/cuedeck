import Foundation

/// The text of a text block: paragraphs with bold, italic and colored parts.
///
/// Stored as markup: `**bold**`, `_italic_` or `*italic*`, `[colored]{#C7ED16}`, a line starting with `- ` is a bullet,
/// and a backslash makes the next of these characters plain text. Same rules as `rich-text.ts` in the web version.
nonisolated struct RichText: Equatable {
    struct Style: Equatable {
        var isBold = false
        var isItalic = false
        /// "#RRGGBB" or "#RRGGBBAA"; nil is the color of the block.
        var color: String?
    }

    struct Run: Equatable {
        var text: String
        var style = Style()
    }

    struct Paragraph: Equatable {
        var isBullet = false
        var runs: [Run] = []

        var text: String { runs.map(\.text).joined() }
    }

    var paragraphs: [Paragraph]

    /// Without markup and bullets.
    var plain: String { paragraphs.map(\.text).joined(separator: "\n") }

    init(paragraphs: [Paragraph]) {
        self.paragraphs = paragraphs
    }

    init(markup: String) {
        let lines = markup.replacing("\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
        paragraphs = lines.map { line in
            let isBullet = line.hasPrefix("- ")
            let scalars = Array((isBullet ? line.dropFirst(2) : line).unicodeScalars)
            return Paragraph(isBullet: isBullet, runs: Self.merged(Self.parse(scalars[...], Style())))
        }
    }

    // MARK: - Reading

    private static let escapable = Set(#"\*_[](){}#+.!`~>-"#.unicodeScalars)

    private static func parse(_ text: ArraySlice<Unicode.Scalar>, _ style: Style) -> [Run] {
        var runs: [Run] = []
        var plain = String.UnicodeScalarView()
        func flush() {
            if !plain.isEmpty { runs.append(Run(text: String(plain), style: style)) }
            plain = String.UnicodeScalarView()
        }
        var position = text.startIndex
        while position < text.endIndex {
            let scalar = text[position]
            let next = position + 1 < text.endIndex ? text[position + 1] : nil
            if scalar == "\\", let next, escapable.contains(next) {
                plain.append(next)
                position += 2
            } else if scalar == "[", let (end, color, after) = coloredPart(in: text, from: position) {
                flush()
                var inner = style
                inner.color = color
                runs += parse(text[position + 1..<end], inner)
                position = after
            } else if scalar == "*" || scalar == "_",
                let (length, end) = emphasis(scalar, in: text, from: position)
            {
                flush()
                var inner = style
                if length == 2 { inner.isBold = true } else { inner.isItalic = true }
                runs += parse(text[position + length..<end], inner)
                position = end + length
            } else {
                plain.append(scalar)
                position += 1
            }
        }
        flush()
        return runs
    }

    private static func isSpace(_ scalar: Unicode.Scalar) -> Bool { scalar == " " || scalar == "\t" }

    /// The end of "**bold**", "*italic*" or "_italic_" starting at `start`, or nil if it is plain text.
    private static func emphasis(
        _ marker: Unicode.Scalar, in text: ArraySlice<Unicode.Scalar>, from start: Int
    ) -> (length: Int, end: Int)? {
        let isDouble = marker == "*" && start + 1 < text.endIndex && text[start + 1] == marker
        let length = isDouble ? 2 : 1
        let first = start + length
        guard first < text.endIndex, !isSpace(text[first]) else { return nil }
        var position = first
        while position < text.endIndex {
            guard text[position] != "\\" else {
                position += 2
                continue
            }
            guard text[position] == marker else {
                position += 1
                continue
            }
            guard marker == "*" else {
                if position > first, !isSpace(text[position - 1]) { return (length, position) }
                position += 1
                continue
            }
            var count = 1
            while position + count < text.endIndex, text[position + count] == marker { count += 1 }
            let closes = position > first && !isSpace(text[position - 1])
            // Of three asterisks the inner one belongs to italic text inside bold text.
            if closes, isDouble, count >= 2 { return (2, position + count - 2) }
            if closes, !isDouble, count != 2 { return (1, position + count - 1) }
            position += count
        }
        return nil
    }

    /// "[text]{#RRGGBB}" starting at `start`: the closing bracket, the color and the position after it.
    private static func coloredPart(
        in text: ArraySlice<Unicode.Scalar>, from start: Int
    ) -> (end: Int, color: String, after: Int)? {
        var depth = 0
        var position = start
        while position < text.endIndex {
            switch text[position] {
            case "\\": position += 1
            case "[": depth += 1
            case "]": depth -= 1
            default: break
            }
            if depth == 0 { break }
            position += 1
        }
        guard position < text.endIndex, position > start + 1 else { return nil }
        let rest = text[(position + 1)...].prefix(11)
        guard let close = rest.firstIndex(of: "}") else { return nil }
        let code = rest[rest.startIndex..<close]
        guard code.count == 8 || code.count == 10, code.starts(with: "{#".unicodeScalars),
            code.dropFirst(2).allSatisfy(\.properties.isASCIIHexDigit)
        else { return nil }
        return (position, String(String.UnicodeScalarView(code.dropFirst())), close + 1)
    }

    static func merged(_ runs: [Run]) -> [Run] {
        runs.reduce(into: []) { result, run in
            guard !run.text.isEmpty else { return }
            if result.last?.style == run.style {
                result[result.count - 1].text += run.text
            } else {
                result.append(run)
            }
        }
    }

    // MARK: - Writing

    var markup: String {
        paragraphs.map { paragraph in
            let text = Self.write(Self.merged(paragraph.runs)[...])
            if paragraph.isBullet { return "- " + text }
            return text.hasPrefix("- ") ? "\\" + text : text
        }
        .joined(separator: "\n")
    }

    /// Color outside, then bold, then italic, so that neighboring markers never run into each other.
    private static func write(_ runs: ArraySlice<Run>) -> String {
        grouped(runs, by: \.style.color).map { colored in
            let text = grouped(colored, by: \.style.isBold).map { bold in
                let text = grouped(bold, by: \.style.isItalic).map { italic in
                    let text = escaped(italic.map(\.text).joined())
                    return italic.first?.style.isItalic == true ? wrapped(text, "_", "_") : text
                }
                .joined()
                return bold.first?.style.isBold == true ? wrapped(text, "**", "**") : text
            }
            .joined()
            guard let color = colored.first?.style.color else { return text }
            return wrapped(text, "[", "]{\(color)}")
        }
        .joined()
    }

    private static func grouped<Key: Equatable>(
        _ runs: ArraySlice<Run>, by key: KeyPath<Run, Key>
    ) -> [ArraySlice<Run>] {
        var groups: [ArraySlice<Run>] = []
        for (position, run) in zip(runs.indices, runs) {
            if let last = groups.last?.last, last[keyPath: key] == run[keyPath: key] {
                groups[groups.count - 1] = runs[groups[groups.count - 1].startIndex...position]
            } else {
                groups.append(runs[position...position])
            }
        }
        return groups
    }

    /// Markers must not touch spaces on their inner side.
    private static func wrapped(_ text: String, _ open: String, _ close: String) -> String {
        let spaces = CharacterSet(charactersIn: " \t")
        let core = text.trimmingCharacters(in: spaces)
        guard !core.isEmpty, let range = text.range(of: core) else { return text }
        return text[..<range.lowerBound] + open + core + close + text[range.upperBound...]
    }

    private static func escaped(_ text: String) -> String {
        text.replacing(/[\\*_\[\]]/) { "\\" + $0.output }
    }
}
