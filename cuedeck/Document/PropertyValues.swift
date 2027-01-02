import Foundation

/// Values by name, as they are in the JSON file. Typed structures read and write them in place, so what this app does
/// not know or cannot read stays.
typealias PropertyValues = [String: JSONValue]

nonisolated protocol PropertyValue {
    init?(json: JSONValue)
    var json: JSONValue { get }
}

nonisolated extension [String: JSONValue] {
    /// nil if the value is missing or of another kind.
    subscript<Typed: PropertyValue>(property name: String) -> Typed? {
        get { self[name].flatMap(Typed.init(json:)) }
        set { self[name] = newValue?.json }
    }
}

/// A typed view of a JSON object, e.g. the properties of a block type or a text style.
nonisolated protocol PropertyGroup: PropertyValue, Equatable {
    var values: PropertyValues { get set }
    init(values: PropertyValues)
}

nonisolated extension PropertyGroup {
    init() { self.init(values: [:]) }

    init?(json: JSONValue) {
        guard let values = json.objectValue else { return nil }
        self.init(values: values)
    }

    var json: JSONValue { .object(values) }
}

nonisolated extension String: PropertyValue {
    init?(json: JSONValue) {
        guard let text = json.stringValue else { return nil }
        self = text
    }

    var json: JSONValue { .string(self) }
}

nonisolated extension Double: PropertyValue {
    init?(json: JSONValue) {
        switch json {
        case .integer(let value): self = Double(value)
        case .number(let value): self = value
        default: return nil
        }
    }

    /// Whole numbers as integers, as they come back from the file; otherwise equal values would count as a change.
    var json: JSONValue { Int(exactly: self).map(JSONValue.integer) ?? .number(self) }
}

nonisolated extension Int: PropertyValue {
    init?(json: JSONValue) {
        guard case .integer(let value) = json else { return nil }
        self = value
    }

    var json: JSONValue { .integer(self) }
}

nonisolated extension Bool: PropertyValue {
    init?(json: JSONValue) {
        guard case .bool(let value) = json else { return nil }
        self = value
    }

    var json: JSONValue { .bool(self) }
}

nonisolated extension Array: PropertyValue where Element: PropertyValue {
    init?(json: JSONValue) {
        guard case .array(let entries) = json else { return nil }
        let values = entries.compactMap(Element.init(json:))
        guard values.count == entries.count else { return nil }
        self = values
    }

    var json: JSONValue { .array(map(\.json)) }
}
