import Foundation

/// Keys for the project-independent actions. Actions missing from stored or imported data keep their defaults,
/// so an action added in a later version gets keys without touching existing settings.
nonisolated struct KeyBindings: Codable, Equatable {
    private var keysByAction: [String: [String]]

    static let defaults = KeyBindings(
        keysByAction: Dictionary(uniqueKeysWithValues: GlobalAction.allCases.map { ($0.rawValue, $0.defaultKeys) }))

    private init(keysByAction: [String: [String]]) {
        self.keysByAction = keysByAction
    }

    init(from decoder: Decoder) throws {
        let stored = try decoder.singleValueContainer().decode([String: [String]].self)
        var merged = Self.defaults.keysByAction
        for action in GlobalAction.allCases {
            if let keys = stored[action.rawValue] {
                merged[action.rawValue] = keys.filter { PresentationKey(parsing: $0) != nil }
            }
        }
        keysByAction = merged
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(keysByAction)
    }

    subscript(action: GlobalAction) -> [String] {
        get { keysByAction[action.rawValue] ?? action.defaultKeys }
        set { keysByAction[action.rawValue] = newValue }
    }
}
