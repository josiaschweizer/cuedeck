import AppKit

enum PresentationAction: Hashable {
    case next
    case previous
    case digit(Int)
    case confirm
    /// Discards a typed slide number, otherwise ends the presentation.
    case escape
    /// One screen: hides or shows the projector window. Two screens: blacks out the projector.
    case toggleProjector
    case swapScreens
    case startGroup(String)
    case toggleTimer(String)
    case resetGroup(String)
    case resetResults
    case switchSource(String)
}

enum PresentationKey: Hashable {
    case code(UInt16)
    case character(String)

    /// Names usable in project.json; anything else must be a single character.
    private static let named: [String: UInt16] = [
        "space": 49, "return": 36, "enter": 76, "tab": 48, "esc": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "pageup": 116, "pagedown": 121, "home": 115, "end": 119,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
        "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "num0": 82, "num1": 83, "num2": 84, "num3": 85, "num4": 86,
        "num5": 87, "num6": 88, "num7": 89, "num8": 91, "num9": 92,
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
}

/// Central key bindings for presenting, kept as a table instead of scattered checks so they can become
/// configurable.
struct KeyRouter {
    var bindings: [PresentationKey: PresentationAction]
    /// Keys from project.json. They win over the standard bindings, but only while their action is applicable
    /// (e.g. "stop" only while the timer runs). Otherwise the standard binding applies, so "1" can stop a timer
    /// during the race and still be used for "number + return" otherwise. The first applicable action wins.
    var projectBindings: [PresentationKey: [PresentationAction]] = [:]

    static let standard = KeyRouter(bindings: [
        .code(124): .next,  // →
        .code(125): .next,  // ↓
        .code(121): .next,  // Page Down
        .code(49): .next,  // Space
        .code(123): .previous,  // ←
        .code(126): .previous,  // ↑
        .code(116): .previous,  // Page Up
        .code(36): .confirm,  // Return
        .code(76): .confirm,  // Enter (keypad)
        .code(53): .escape,  // Esc
        .character("b"): .toggleProjector,
        .character("s"): .swapScreens,
    ])

    static func forProject(_ project: ProjectModel) -> KeyRouter {
        var router = KeyRouter.standard
        func bind(_ text: String?, _ action: PresentationAction) {
            guard let key = PresentationKey(parsing: text) else { return }
            router.projectBindings[key, default: []].append(action)
        }
        // Sorted so that keys bound twice resolve in a stable order.
        for (id, timer) in project.timers.sorted(by: { $0.key < $1.key }) {
            bind(timer.stopKey, .toggleTimer(id))
        }
        for (id, group) in project.timerGroups.sorted(by: { $0.key < $1.key }) {
            bind(group.startKey, .startGroup(id))
            bind(group.resetKey, .resetGroup(id))
        }
        for (id, slot) in project.sources.sorted(by: { $0.key < $1.key }) {
            bind(slot.switchKey, .switchSource(id))
        }
        bind(project.settings.resetResultsKey, .resetResults)
        return router
    }

    /// Returns the action for a key press, or nil to pass the event on (e.g. ⌘Q).
    /// `applicable` tells whether a project action makes sense right now.
    func action(for event: NSEvent, applicable: (PresentationAction) -> Bool = { _ in true }) -> PresentationAction? {
        guard event.type == .keyDown else { return nil }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        guard modifiers.isEmpty else { return nil }
        let characters = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // Key codes before characters, so "num1" beats "1".
        var candidates = projectBindings[.code(event.keyCode)] ?? []
        if characters.count == 1 { candidates += projectBindings[.character(characters)] ?? [] }
        if let action = candidates.first(where: applicable) { return action }

        if let action = bindings[.code(event.keyCode)] { return action }
        guard !characters.isEmpty else { return nil }
        if characters.count == 1, let digit = Int(characters) { return .digit(digit) }
        return bindings[.character(characters)]
    }
}
