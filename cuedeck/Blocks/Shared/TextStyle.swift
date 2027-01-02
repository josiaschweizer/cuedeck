import Foundation

nonisolated struct TextStyle: PropertyGroup {
    var values: PropertyValues

    /// Font family, e.g. "Geist Mono"; falls back to the system font if not installed.
    var font: String? {
        get { values[property: "font"] }
        set { values[property: "font"] = newValue }
    }
    /// One of `BlockFont.weights`, e.g. "light", "regular", "medium".
    var weight: String? {
        get { values[property: "weight"] }
        set { values[property: "weight"] = newValue }
    }
    /// Percent of the font size, as in Figma (e.g. -2).
    var letterSpacing: Double? {
        get { values[property: "letterSpacing"] }
        set { values[property: "letterSpacing"] = newValue }
    }
    /// Font size in pixels of the 1920-wide slide.
    var size: Double? {
        get { values[property: "size"] }
        set { values[property: "size"] = newValue }
    }
    var color: String? {
        get { values[property: "color"] }
        set { values[property: "color"] = newValue }
    }
    /// "left", "center" or "right".
    var align: String? {
        get { values[property: "align"] }
        set { values[property: "align"] = newValue }
    }
    /// "top", "middle" or "bottom".
    var verticalAlign: String? {
        get { values[property: "verticalAlign"] }
        set { values[property: "verticalAlign"] = newValue }
    }
    /// Percent of the font size, as in Figma (e.g. 120).
    var lineHeight: Double? {
        get { values[property: "lineHeight"] }
        set { values[property: "lineHeight"] = newValue }
    }

    init(values: PropertyValues) {
        self.values = values
    }

    init(
        font: String? = nil, weight: String? = nil, letterSpacing: Double? = nil, size: Double? = nil,
        color: String? = nil, align: String? = nil
    ) {
        values = [:]
        self.font = font
        self.weight = weight
        self.letterSpacing = letterSpacing
        self.size = size
        self.color = color
        self.align = align
    }
}

extension PropertyDescription {
    /// A `TextStyle`. Only text with several lines has a vertical alignment and a line height.
    static func style(
        _ title: String, standardSize: Double?, standardAlign: String, hasLines: Bool
    ) -> PropertyDescription {
        var properties = [
            PropertyDescription("font", "Schrift", .font, standard: "", help: "Family, e.g. Geist Mono."),
            PropertyDescription(
                "weight", "Schnitt",
                .choice(
                    BlockFont.weights.map { Choice(value: $0, title: BlockFont.face($0)) }, isSegmented: false),
                standard: "regular"),
            PropertyDescription(
                "size", "Grösse", .number(1...2000, unit: "px"), standard: standardSize?.json,
                help: "Pixels on the 1920 px wide slide."),
            PropertyDescription("color", "Farbe", .color, standard: "#FFFFFF"),
            PropertyDescription(
                "letterSpacing", "Laufweite", .number(-100...1000, unit: "%"), standard: 0,
                help: "Percent of the font size, as in Figma."),
            PropertyDescription(
                "align", "Ausrichtung",
                .choice(
                    [
                        Choice(value: "left", title: "Links", systemImage: "text.alignleft"),
                        Choice(value: "center", title: "Mitte", systemImage: "text.aligncenter"),
                        Choice(value: "right", title: "Rechts", systemImage: "text.alignright"),
                    ], isSegmented: true),
                standard: .string(standardAlign)),
        ]
        if hasLines {
            properties += [
                PropertyDescription(
                    "verticalAlign", "Im Rahmen",
                    .choice(
                        [
                            Choice(value: "top", title: "Oben", systemImage: "align.vertical.top"),
                            Choice(value: "middle", title: "Mitte", systemImage: "align.vertical.center"),
                            Choice(value: "bottom", title: "Unten", systemImage: "align.vertical.bottom"),
                        ], isSegmented: true),
                    standard: "top"),
                PropertyDescription(
                    "lineHeight", "Zeilenhöhe", .number(10...1000, unit: "%"), standard: 120,
                    help: "Percent of the font size."),
            ]
        }
        // AI apps get one description for all types, with the defaults of the longest one.
        let help = hasLines ? "Look of the text." : "In timer and timerResult the text is centered by default."
        return PropertyDescription("style", title, .group(properties, isSection: true), help: help)
    }
}
