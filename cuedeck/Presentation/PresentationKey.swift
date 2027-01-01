import AppKit

/// A key as stored in settings and the presentation: a name for keys without a printable character ("pagedown",
/// "f5"), otherwise the character itself ("g", "1", ".").
nonisolated enum PresentationKey: Hashable {
    case code(UInt16)
    case character(String)

    private static let named: [String: UInt16] = [
        "space": 49, "return": 36, "enter": 76, "tab": 48, "esc": 53, "delete": 51,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "pageup": 116, "pagedown": 121, "home": 115, "end": 119,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
        "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "num0": 82, "num1": 83, "num2": 84, "num3": 85, "num4": 86,
        "num5": 87, "num6": 88, "num7": 89, "num8": 91, "num9": 92,
    ]

    private static let namesByCode = Dictionary(
        named.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })

    private static let displayNames: [String: String] = [
        "space": "Leertaste", "return": "↩", "enter": "Enter", "tab": "⇥", "esc": "Esc", "delete": "⌫",
        "left": "←", "right": "→", "down": "↓", "up": "↑",
        "pageup": "Bild ↑", "pagedown": "Bild ↓", "home": "Pos1", "end": "Ende",
    ]

    init?(parsing text: String?) {
        guard let raw = text?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        let lower = raw.lowercased()
        if let code = Self.named[lower] {
            self = .code(code)
        } else if lower.count == 1 {
            self = .character(lower)
        } else {
            return nil
        }
    }

    /// The name to store for a key press, or nil for presses that cannot be bound (modifier shortcuts, dead keys).
    @MainActor static func name(for event: NSEvent) -> String? {
        guard event.type == .keyDown,
            event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        else { return nil }
        if let name = namesByCode[event.keyCode] { return name }
        guard let characters = event.charactersIgnoringModifiers?.lowercased(), characters.count == 1,
            let scalar = characters.unicodeScalars.first,
            !CharacterSet.controlCharacters.contains(scalar),
            // Function keys without a name (e.g. F13 and up) arrive as private-use characters.
            !(0xF700...0xF8FF).contains(scalar.value)
        else { return nil }
        return characters
    }

    /// Short German label for the UI, e.g. "Bild ↓", "F5", "G".
    static func displayName(_ name: String) -> String {
        let lower = name.lowercased()
        if let display = displayNames[lower] { return display }
        if lower.hasPrefix("num"), lower.count == 4 { return "Ziffernblock \(lower.suffix(1))" }
        if lower.hasPrefix("f"), lower.count > 1, Int(lower.dropFirst()) != nil { return lower.uppercased() }
        return name.uppercased()
    }
}
