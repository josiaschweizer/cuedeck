import SwiftUI

nonisolated struct ShapeProperties: PropertyGroup {
    var values: PropertyValues

    /// "rectangle" or "ellipse".
    var shape: String? {
        get { values[property: "shape"] }
        set { values[property: "shape"] = newValue }
    }
    /// "#RRGGBB" or "#RRGGBBAA" inside the shape; nil is empty.
    var color: String? {
        get { values[property: "color"] }
        set { values[property: "color"] = newValue }
    }
    /// nil is no outline.
    var stroke: Stroke? {
        get { values[property: "stroke"] }
        set { values[property: "stroke"] = newValue }
    }
    /// Corner radius of a rectangle in pixels of the 1920-wide slide.
    var radius: Double? {
        get { values[property: "radius"] }
        set { values[property: "radius"] = newValue }
    }
}

struct ShapeBlock: BlockDefinition {
    let type = "shape"
    let help = "Rectangle or ellipse."

    private static let standardColor = "#C7ED16"

    let presets = [
        BlockPreset(
            id: "rectangle", title: "Rechteck", systemImage: "rectangle", size: CGSize(width: 400, height: 260),
            group: .shape, key: ToolKey(character: "r"), keywords: "Viereck Form"
        ) { block, _ in
            block[ShapeProperties.self].shape = "rectangle"
            block[ShapeProperties.self].color = Self.standardColor
        },
        BlockPreset(
            id: "ellipse", title: "Ellipse", systemImage: "circle", size: CGSize(width: 300, height: 300),
            group: .shape, key: ToolKey(character: "o"), keywords: "Kreis Form"
        ) { block, _ in
            block[ShapeProperties.self].shape = "ellipse"
            block[ShapeProperties.self].color = Self.standardColor
        },
    ]

    let properties: [PropertyDescription] = [
        PropertyDescription(
            "shape", "Form",
            .choice(
                [
                    PropertyDescription.Choice(value: "rectangle", title: "Rechteck"),
                    PropertyDescription.Choice(value: "ellipse", title: "Ellipse"),
                ], isSegmented: true),
            standard: "rectangle"),
        PropertyDescription(
            "color", "Füllung", .color, switchedOn: .string(Self.standardColor),
            help: "Color inside, #RRGGBB or #RRGGBBAA. Without it only the stroke is visible."),
        .stroke(
            "Rand", colorTitle: "Randfarbe", switchedOn: Stroke(color: "#FFFFFF", width: 4),
            help: "Outline, inside the frame."),
        {
            var radius = PropertyDescription.radius
            radius.condition = PropertyDescription.Condition(name: "shape", isNot: "ellipse")
            return radius
        }(),
    ]

    func view(for block: Block) -> AnyView { AnyView(ShapeBlockView(block: block)) }

    func preset(for block: Block) -> BlockPreset { presets[block[ShapeProperties.self].shape == "ellipse" ? 1 : 0] }

    func check(_ block: Block, _ check: inout BlockCheck) {
        if block[ShapeProperties.self].color == nil, block[ShapeProperties.self].stroke == nil {
            check.problem("has neither a color nor a stroke, so it is invisible.")
        }
    }
}
