import AppKit
import SwiftUI

nonisolated struct TextProperties: PropertyGroup {
    var values: PropertyValues

    /// Markup as `RichText` reads it.
    var text: String? {
        get { values[property: "text"] }
        set { values[property: "text"] = newValue }
    }
    var style: TextStyle {
        get { values[property: "style"] ?? TextStyle() }
        set { values[property: "style"] = newValue }
    }
    /// Where this Mac wrapped the lines, so that the web version wraps them the same.
    var wrap: TextWrap? {
        get { values[property: "wrap"] }
        set { values[property: "wrap"] = newValue }
    }
}

/// Line breaks of a text block. They only count as long as the block still has the width they were made for.
nonisolated struct TextWrap: PropertyValue, Equatable {
    /// The block's `w`.
    var width: Double
    /// Where a line starts that was wrapped, in UTF-16 units of the plain text (without markup and bullets).
    var breaks: [Int]
    /// Keeps the breaks at any width. Only while a text moves to another slide, never in the file.
    var isFixed = false

    init(width: Double, breaks: [Int], isFixed: Bool = false) {
        self.width = width
        self.breaks = breaks
        self.isFixed = isFixed
    }

    init?(json: JSONValue) {
        guard let values = json.objectValue, let width: Double = values[property: "width"],
            let breaks: [Int] = values[property: "breaks"]
        else { return nil }
        self.init(width: width, breaks: breaks, isFixed: values[property: "isFixed"] ?? false)
    }

    var json: JSONValue {
        var values = ["width": width.json, "breaks": breaks.json]
        if isFixed { values["isFixed"] = true }
        return .object(values)
    }
}

/// Text of several lines, written directly on the slide.
struct TextBlock: BlockDefinition {
    let type = "text"
    let help = "Text of one or more lines."

    let presets = [
        BlockPreset(
            id: "text", title: "Text", systemImage: "textformat", size: CGSize(width: 800, height: 77), group: .text,
            key: ToolKey(character: "t"), keywords: "Titel Liste Aufzählung"
        ) { block, _ in
            block[TextProperties.self].text = "Text"
            block[TextProperties.self].style = Self.newStyle
        }
    ]

    private static let newStyle = TextStyle(
        font: "Geist", weight: "regular", size: 64, color: "#FFFFFF", align: "left")

    let properties: [PropertyDescription] = [
        PropertyDescription(
            "text", nil, .markup,
            help: "Lines separated by \\n. **bold**, _italic_, [colored]{#C7ED16}; a line starting with \"- \" is a "
                + "bullet. Put a backslash before * _ [ ] that should be shown."),
        .style("Schrift", standardSize: TextLayout.defaultSize, standardAlign: "left", hasLines: true),
        PropertyDescription("wrap", nil, .automatic),
    ]

    func view(for block: Block) -> AnyView { AnyView(TextBlockView(block: block)) }

    /// Lines without text do not count.
    func partCount(of block: Block) -> Int {
        max(RichText(markup: block[TextProperties.self].text ?? "").paragraphs.filter { !$0.text.isEmpty }.count, 1)
    }

    func view(for block: Block, part: Int) -> AnyView { AnyView(TextBlockView(block: block, part: part)) }

    /// A text that is wrapped differently on the two slides would jump between lines on its way.
    func blend(_ earlier: Block, _ later: Block, _ progress: Double) -> PropertyValues? {
        guard var values = properties.blend(earlier.properties, later.properties, progress) else { return nil }
        func wrapping(_ block: Block) -> [Int] {
            let wrap = block[TextProperties.self].wrap
            return wrap.flatMap { $0.width == block.w ? $0.breaks : nil } ?? TextLayout(block).breaks
        }
        let breaks = wrapping(later)
        guard breaks == wrapping(earlier) else { return nil }
        values[property: "wrap"] = TextWrap(width: later.w, breaks: breaks, isFixed: true)
        return values
    }

    func summary(of block: Block, in project: ProjectModel) -> String {
        let text = plainText(of: block)?.replacing("\n", with: " ") ?? ""
        return text.isEmpty ? "Text" : String(text.prefix(40))
    }

    func editMode(for block: Block, _ context: BlockEditContext) -> (any BlockEditMode)? {
        TextEditingSession(
            slideID: context.slideID, blockID: block.id, selectsAll: context.isNew, editor: context.editor)
    }

    let editsNewBlocks = true

    func adaptToLightBackground(_ block: inout Block) { block[TextProperties.self].style.color = "#111111" }

    /// Stores the line breaks and makes the block high enough.
    func update(_ block: inout Block, since old: Block?) {
        let properties = block[TextProperties.self]
        if let old, properties.wrap != nil, old.w == block.w, old[TextProperties.self].text == properties.text,
            old[TextProperties.self].style == properties.style
        {
            return
        }
        let layout = TextLayout(block)
        block[TextProperties.self].wrap = TextWrap(width: block.w, breaks: layout.breaks)
        block.h = max(block.h, layout.textHeight / BlockFrame.slideSize.height * 100)
    }

    func contents(of pasteboard: NSPasteboard) -> [BlockContent] {
        guard let text = pasteboard.string(forType: .string), !text.isEmpty else { return [] }
        let paragraphs = text.split(separator: /\r?\n/, omittingEmptySubsequences: false)
            .map { RichText.Paragraph(runs: [RichText.Run(text: String($0))]) }
        var block = Block(type: type)
        block.frame = BlockFrame(size: presets[0].size, centeredAt: .zero)
        block[TextProperties.self].text = RichText(paragraphs: paragraphs).markup
        block[TextProperties.self].style = Self.newStyle
        return [BlockContent(block: block)]
    }

    func plainText(of block: Block) -> String? {
        block[TextProperties.self].text.map { RichText(markup: $0).plain }
    }

    func check(_ block: Block, _ check: inout BlockCheck) {
        if (plainText(of: block) ?? "").allSatisfy(\.isWhitespace) { check.hint("the text is empty.") }
        // Rounding in the percentages must not count.
        if TextLayout(block).textHeight > block.h / 100 * BlockFrame.slideSize.height + 1 {
            check.hint("the text is higher than its block.")
        }
        check.checkFont(block[TextProperties.self].style)
    }

    /// Grows with the text, see `update`.
    func naturalHeight(of block: Block, media: [String: Data]) -> Double? { 0 }
}
