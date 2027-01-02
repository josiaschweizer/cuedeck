import SwiftUI

nonisolated struct LineProperties: PropertyGroup {
    var values: PropertyValues

    var stroke: Stroke {
        get { values[property: "stroke"] ?? Stroke() }
        set { values[property: "stroke"] = newValue }
    }
    /// The line goes from the frame's bottom left to its top right, and not from the top left to the bottom right.
    var isFlipped: Bool {
        get { values[property: "flipped"] ?? false }
        set { values[property: "flipped"] = newValue ? true : nil }
    }
    /// "none" or "arrow".
    var startCap: String? {
        get { values[property: "startCap"] }
        set { values[property: "startCap"] = newValue }
    }
    var endCap: String? {
        get { values[property: "endCap"] }
        set { values[property: "endCap"] = newValue }
    }
}

struct LineBlock: BlockDefinition {
    let type = "line"
    let help = "Line or arrow from corner to corner of its frame. Horizontal: h 0, vertical: w 0."

    let presets = [
        BlockPreset(
            id: "line", title: "Linie", systemImage: "line.diagonal", size: CGSize(width: 500, height: 0),
            group: .shape, key: ToolKey(character: "l"), keywords: "Strich"
        ) { block, _ in
            block[LineProperties.self].stroke = Stroke(color: "#FFFFFF", width: 6)
        },
        BlockPreset(
            id: "arrow", title: "Pfeil", systemImage: "arrow.right", size: CGSize(width: 500, height: 0),
            group: .shape, key: ToolKey(character: "l", withShift: true)
        ) { block, _ in
            block[LineProperties.self].stroke = Stroke(color: "#FFFFFF", width: 6)
            block[LineProperties.self].endCap = "arrow"
        },
    ]

    private static let caps: PropertyDescription.Kind = .choice(
        [
            PropertyDescription.Choice(value: "none", title: "Ohne"),
            PropertyDescription.Choice(value: "arrow", title: "Pfeil"),
        ], isSegmented: true)

    let properties: [PropertyDescription] = [
        .stroke("Strich", colorTitle: "Farbe", help: "The line itself."),
        PropertyDescription("startCap", "Anfang", Self.caps, standard: "none", help: "Left end."),
        PropertyDescription("endCap", "Ende", Self.caps, standard: "none", help: "Right end."),
        PropertyDescription(
            "flipped", nil, .toggle, standard: false,
            help: "false goes from the top left to the bottom right corner of the frame, true from the bottom left to "
                + "the top right. The start is always on the left."),
    ]

    /// A straight line has no width or height.
    let minimumSize = 0.0

    func view(for block: Block) -> AnyView { AnyView(LineBlockView(block: block)) }

    func preset(for block: Block) -> BlockPreset {
        let properties = block[LineProperties.self]
        return presets[[properties.startCap, properties.endCap].contains("arrow") ? 1 : 0]
    }

    /// A slanted line covers a large frame, so only clicks close to it count.
    func outline(of block: Block) -> Path? {
        let line = LineGeometry(block)
        return Path { path in
            path.move(to: line.start)
            path.addLine(to: line.end)
        }
        .strokedPath(StrokeStyle(lineWidth: max(block[LineProperties.self].stroke.shownWidth, 1)))
    }

    func handles(of block: Block) -> [BlockHandle]? {
        let (start, end) = block.lineEnds
        return [
            BlockHandle(id: 0, position: start, anchor: end) { block, point in
                var block = block
                block.setLineEnds(start: point, end: end)
                return block
            },
            BlockHandle(id: 1, position: end, anchor: start) { block, point in
                var block = block
                block.setLineEnds(start: start, end: point)
                return block
            },
        ]
    }

    func place(_ block: inout Block, from start: CGPoint, to end: CGPoint) { block.setLineEnds(start: start, end: end) }

    func adaptToLightBackground(_ block: inout Block) { block[LineProperties.self].stroke.color = "#111111" }

    func check(_ block: Block, _ check: inout BlockCheck) {
        if block.w <= 0, block.h <= 0 { check.problem("the line has no length.") }
    }

    func naturalHeight(of block: Block, media: [String: Data]) -> Double? { 0 }
}

extension Block {
    /// The end points of a line block in percent of the slide.
    var lineEnds: (start: CGPoint, end: CGPoint) {
        self[LineProperties.self].isFlipped
            ? (CGPoint(x: x, y: y + h), CGPoint(x: x + w, y: y)) : (CGPoint(x: x, y: y), CGPoint(x: x + w, y: y + h))
    }

    /// Places a line block. The start is always stored as the left end, so the caps may swap.
    mutating func setLineEnds(start: CGPoint, end: CGPoint) {
        let (left, right) = end.x < start.x ? (end, start) : (start, end)
        var properties = self[LineProperties.self]
        if end.x < start.x {
            (properties.startCap, properties.endCap) = (properties.endCap, properties.startCap)
        }
        x = left.x
        y = min(left.y, right.y)
        w = right.x - left.x
        h = abs(right.y - left.y)
        properties.isFlipped = right.y < left.y
        self[LineProperties.self] = properties
    }
}
