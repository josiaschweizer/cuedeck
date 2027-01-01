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

/// Central key bindings for presenting, kept as a table instead of scattered checks. App-wide bindings come from
/// `KeyBindingStore`, project bindings from the presentation.
struct KeyRouter {
    var bindings: [PresentationKey: PresentationAction]
    /// Keys from the presentation. They win over the app-wide bindings, but only while their action is applicable
    /// (e.g. "stop" only while the timer runs). Otherwise the app-wide binding applies, so "1" can stop a timer
    /// during the race and still be used for "number + return" otherwise. The first applicable action wins.
    var projectBindings: [PresentationKey: [PresentationAction]] = [:]

    init(global: KeyBindings) {
        var bindings: [PresentationKey: PresentationAction] = [:]
        // Actions in their fixed order, so a key assigned twice (shown as a conflict) resolves predictably.
        for action in GlobalAction.allCases {
            for key in global[action].compactMap(PresentationKey.init(parsing:)) where bindings[key] == nil {
                bindings[key] = action.presentationAction
            }
        }
        self.bindings = bindings
    }

    init(project: ProjectModel, global: KeyBindings) {
        self.init(global: global)
        for (action, keys) in Self.projectKeys(project) {
            for key in keys.compactMap(PresentationKey.init(parsing:)) {
                projectBindings[key, default: []].append(action)
            }
        }
    }

    /// All project actions with their keys, sorted by id so that keys bound twice resolve in a stable order.
    static func projectKeys(_ project: ProjectModel) -> [(PresentationAction, [String])] {
        var result: [(PresentationAction, [String])] = []
        for (id, timer) in project.timers.sorted(by: { $0.key < $1.key }) {
            result.append((.toggleTimer(id), timer.stopKeys))
        }
        for (id, group) in project.timerGroups.sorted(by: { $0.key < $1.key }) {
            result.append((.startGroup(id), group.startKeys))
            result.append((.resetGroup(id), group.resetKeys))
        }
        for (id, slot) in project.sources.sorted(by: { $0.key < $1.key }) {
            result.append((.switchSource(id), slot.switchKeys))
        }
        result.append((.resetResults, project.settings.resetResultsKey?.keys ?? []))
        return result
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
