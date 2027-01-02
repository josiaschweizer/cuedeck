import Foundation

/// One property of a block type, described as data. The inspector, the checks, the clipboard and the tools for AI apps
/// are built from it.
nonisolated struct PropertyDescription: Identifiable {
    enum Kind {
        /// One line of text.
        case text
        /// Text with markup as `RichText` reads it.
        case markup
        case number(ClosedRange<Double>, unit: String)
        case toggle
        /// "#RRGGBB" or "#RRGGBBAA".
        case color
        /// Name of a font family; empty is the system font.
        case font
        case choice([Choice], isSegmented: Bool)
        /// Lengths of dashes and gaps; its group also has a "width".
        case dashes
        /// Id of a timer.
        case timer
        /// Id of a source slot.
        case source
        /// Path of a file in the presentation.
        case media
        /// Part of a picture in percent: x, y, w and h.
        case area
        /// Nested values, with a section of their own in the inspector or among the others.
        case group([PropertyDescription], isSection: Bool)
        /// Kept by the app itself; nobody else should write it.
        case automatic
    }

    struct Choice {
        var value: String
        var title: String
        var systemImage: String?
    }

    struct Condition {
        var name: String
        var isNot: String
    }

    var name: String
    /// Label in the inspector; nil if the property is not shown there.
    var title: String?
    var kind: Kind
    /// What a missing value means.
    var standard: JSONValue?
    /// Shows a switch in the inspector: off removes the value, on sets this one.
    var switchedOn: JSONValue?
    /// The property only counts while this holds.
    var condition: Condition?
    /// For AI apps, in English.
    var help: String

    var id: String { name }

    init(
        _ name: String, _ title: String? = nil, _ kind: Kind, standard: JSONValue? = nil, switchedOn: JSONValue? = nil,
        condition: Condition? = nil, help: String = ""
    ) {
        self.name = name
        self.title = title
        self.kind = kind
        self.standard = standard
        self.switchedOn = switchedOn
        self.condition = condition
        self.help = help
    }

    func applies(to values: PropertyValues) -> Bool {
        guard let condition else { return true }
        return values[condition.name]?.stringValue != condition.isNot
    }

    /// Whether a value is of this kind. Unreadable values are ignored when drawing.
    func accepts(_ value: JSONValue) -> Bool {
        switch kind {
        case .text, .markup, .font, .timer, .source, .media, .choice: value.stringValue != nil
        case .number: Double(json: value) != nil
        case .toggle: Bool(json: value) != nil
        case .color: value.stringValue.map(Self.isColor) ?? false
        case .dashes: [Double](json: value) != nil
        case .area, .group: value.objectValue != nil
        case .automatic: true
        }
    }

    private static func isColor(_ text: String) -> Bool {
        text.wholeMatch(of: /#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})/) != nil
    }
}

nonisolated extension [PropertyDescription] {
    /// The values of all properties of a kind, e.g. the timers a block refers to.
    func references(in values: PropertyValues, where isWanted: (PropertyDescription.Kind) -> Bool) -> Set<String> {
        reduce(into: []) { result, property in
            guard let value = values[property.name] else { return }
            if case .group(let nested, _) = property.kind {
                result.formUnion(nested.references(in: value.objectValue ?? [:], where: isWanted))
            } else if isWanted(property.kind), let id = value.stringValue {
                result.insert(id)
            }
        }
    }
}

// MARK: - Properties that several types have

nonisolated extension PropertyDescription {
    static let timer = PropertyDescription("timer", "Timer", .timer, help: "Id of a timer.")

    static let radius = PropertyDescription(
        "radius", "Eckenradius", .number(0...2000, unit: "px"), standard: 0,
        help: "Corner radius in pixels of the 1920 px wide slide.")

    static let fill = PropertyDescription(
        "fill", "Darstellung",
        .choice([Choice(value: "fill", title: "Füllen"), Choice(value: "fit", title: "Einpassen")], isSegmented: true),
        standard: "fill", help: "How the picture fits its frame: fill crops to the frame, fit shows everything.")
}

nonisolated extension JSONValue: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral {
    init(stringLiteral value: String) { self = .string(value) }
    init(integerLiteral value: Int) { self = .integer(value) }
    init(booleanLiteral value: Bool) { self = .bool(value) }
}
