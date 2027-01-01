import Foundation

/// Key names as `PresentationKey(parsing:)` reads them ("g", "pagedown", "f5"). Decodes from a single string,
/// as older files store it, or from an array; a single key is written back as a string so those files keep
/// their shape.
nonisolated struct KeyList: Codable, Equatable, Hashable {
    var keys: [String]

    init(_ keys: [String]) {
        self.keys = keys
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let single = try? container.decode(String.self) {
            keys = [single]
        } else {
            keys = try container.decode([String].self)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if keys.count == 1 {
            try container.encode(keys[0])
        } else {
            try container.encode(keys)
        }
    }

    /// Empty lists become nil, so a cleared key disappears from the presentation instead of leaving `[]`.
    static func optional(_ keys: [String]) -> KeyList? {
        keys.isEmpty ? nil : KeyList(keys)
    }
}
