import SwiftUI

/// Outline of a shape, or a line itself.
nonisolated struct Stroke: PropertyGroup {
    static let defaultWidth = 4.0

    var values: PropertyValues

    /// "#RRGGBB" or "#RRGGBBAA".
    var color: String? {
        get { values[property: "color"] }
        set { values[property: "color"] = newValue }
    }
    /// Pixels of the 1920-wide slide.
    var width: Double? {
        get { values[property: "width"] }
        set { values[property: "width"] = newValue }
    }
    /// Lengths of dashes and gaps in slide pixels; nil is solid.
    var dash: [Double]? {
        get { values[property: "dash"] }
        set { values[property: "dash"] = newValue }
    }

    var shownWidth: Double { max(width ?? Self.defaultWidth, 0) }

    init(values: PropertyValues) {
        self.values = values
    }

    init(color: String? = nil, width: Double? = nil, dash: [Double]? = nil) {
        values = [:]
        self.color = color
        self.width = width
        self.dash = dash
    }
}

extension Stroke {
    var shownColor: Color { color.flatMap(Color.init(hex:)) ?? .white }

    func style(scale: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: shownWidth * scale, dash: (dash ?? []).map { max($0, 0) * scale })
    }
}

nonisolated extension PropertyDescription {
    /// A `Stroke`. With `switchedOn`, a block can also have none.
    static func stroke(
        _ title: String, colorTitle: String, switchedOn: Stroke? = nil, help: String
    ) -> PropertyDescription {
        PropertyDescription(
            "stroke", title,
            .group(
                [
                    PropertyDescription("color", colorTitle, .color, standard: "#FFFFFF"),
                    PropertyDescription(
                        "width", "Stärke", .number(0...1000, unit: "px"), standard: Stroke.defaultWidth.json,
                        help: "Pixels on the 1920 px wide slide."),
                    PropertyDescription(
                        "dash", "Gestrichelt", .dashes,
                        help: "Lengths of dashes and gaps in pixels; leave out for a solid line."),
                ], isSection: false),
            switchedOn: switchedOn?.json, help: help)
    }
}
