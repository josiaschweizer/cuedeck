import Foundation

/// Fields of a JSON object that this app does not know, or whose value it cannot read. Kept with the model they belong
/// to and written back unchanged.
typealias UnknownFields = [String: JSONValue]

nonisolated private struct FieldName: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// Reads the known fields of an object and collects the rest in `unknown`.
nonisolated struct FieldReader {
    private let container: KeyedDecodingContainer<FieldName>
    private(set) var unknown: UnknownFields = [:]

    /// List and dictionary entries that are broken go to this field of the same object, by the field they come from.
    static let unreadable = "unreadable"

    init(_ decoder: Decoder) throws {
        container = try decoder.container(keyedBy: FieldName.self)
        for key in container.allKeys { unknown[key.stringValue] = try container.decode(JSONValue.self, forKey: key) }
    }

    /// The field's value, or nil if it is missing or not readable as `Value`.
    mutating func take<Value: Decodable>(_ name: String, as type: Value.Type = Value.self) -> Value? {
        guard unknown[name] != nil, let value = try? container.decode(type, forKey: FieldName(stringValue: name)) else {
            return nil
        }
        unknown[name] = nil
        return value
    }

    /// The readable entries of a list; one broken entry does not hide the others.
    mutating func takeList<Value: Decodable>(_ name: String, of type: Value.Type = Value.self) -> [Value]? {
        guard let entries = take(name, as: [Entry<Value>].self) else { return nil }
        let broken = entries.compactMap(\.broken)
        if !broken.isEmpty { keep(.array(broken), from: name) }
        return entries.compactMap(\.value)
    }

    mutating func takeDictionary<Value: Decodable>(
        _ name: String, of type: Value.Type = Value.self
    ) -> [String: Value]? {
        guard let entries = take(name, as: [String: Entry<Value>].self) else { return nil }
        let broken = entries.compactMapValues(\.broken)
        if !broken.isEmpty { keep(.object(broken), from: name) }
        return entries.compactMapValues(\.value)
    }

    func missing(_ name: String) -> DecodingError {
        .keyNotFound(
            FieldName(stringValue: name),
            DecodingError.Context(codingPath: container.codingPath, debugDescription: "\(name) is missing"))
    }

    private mutating func keep(_ broken: JSONValue, from name: String) {
        var all = unknown[Self.unreadable]?.objectValue ?? [:]
        switch (all[name], broken) {
        case (.array(let old), .array(let new)): all[name] = .array(old + new)
        case (.object(let old), .object(let new)): all[name] = .object(old.merging(new) { $1 })
        default: all[name] = broken
        }
        unknown[Self.unreadable] = .object(all)
    }

    private struct Entry<Value: Decodable>: Decodable {
        var value: Value?
        var broken: JSONValue?

        init(from decoder: Decoder) throws {
            value = try? Value(from: decoder)
            if value == nil { broken = try JSONValue(from: decoder) }
        }
    }
}

/// Writes the known fields of an object and then the unknown ones that were not replaced.
nonisolated struct FieldWriter {
    private var container: KeyedEncodingContainer<FieldName>
    private var remaining: UnknownFields

    init(_ encoder: Encoder, unknown: UnknownFields) {
        container = encoder.container(keyedBy: FieldName.self)
        remaining = unknown
    }

    mutating func put(_ name: String, _ value: (some Encodable)?) throws {
        guard let value else { return }
        remaining[name] = nil
        try container.encode(value, forKey: FieldName(stringValue: name))
    }

    /// A field that is always written. While it still has its default, an unreadable value from the file stays.
    mutating func put<Value: Encodable & Equatable>(_ name: String, _ value: Value, default standard: Value) throws {
        if value == standard, remaining[name] != nil { return }
        try put(name, value)
    }

    mutating func finish() throws {
        for (name, value) in remaining { try container.encode(value, forKey: FieldName(stringValue: name)) }
    }
}
