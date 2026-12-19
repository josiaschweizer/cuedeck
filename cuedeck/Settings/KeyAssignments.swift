import Foundation

/// Every action with its keys, app-wide and of one project, to find keys assigned more than once.
struct KeyAssignments {
    struct Entry {
        let id: String
        let title: String
        let keys: [PresentationKey]
    }

    let entries: [Entry]

    init(global: KeyBindings, project: ProjectModel?) {
        var entries = GlobalAction.allCases.map {
            Entry(id: Self.id(for: $0), title: $0.title, keys: global[$0].compactMap(PresentationKey.init(parsing:)))
        }
        if let project {
            for (action, keys) in KeyRouter.projectKeys(project) {
                entries.append(
                    Entry(
                        id: Self.id(for: action), title: Self.title(for: action, in: project),
                        keys: keys.compactMap(PresentationKey.init(parsing:))))
            }
        }
        self.entries = entries
    }

    /// Titles of the other actions that use `key`.
    func conflicts(for key: String, excluding id: String) -> [String] {
        guard let parsed = PresentationKey(parsing: key) else { return [] }
        return entries.filter { $0.id != id && $0.keys.contains(parsed) }.map(\.title)
    }

    /// Writes the keys of a project action back into the project.
    static func setKeys(_ keys: [String], for action: PresentationAction, in project: inout ProjectModel) {
        switch action {
        case .startGroup(let group): project.timerGroups[group]?.startKeys = keys
        case .resetGroup(let group): project.timerGroups[group]?.resetKeys = keys
        case .toggleTimer(let timer): project.timers[timer]?.stopKeys = keys
        case .switchSource(let slot): project.sources[slot]?.switchKeys = keys
        case .resetResults: project.settings.resetResultsKey = KeyList.optional(keys)
        default: break
        }
    }

    static func id(for action: GlobalAction) -> String { "global.\(action.rawValue)" }

    static func id(for action: PresentationAction) -> String {
        switch action {
        case .startGroup(let group): "group.start.\(group)"
        case .resetGroup(let group): "group.reset.\(group)"
        case .toggleTimer(let timer): "timer.\(timer)"
        case .switchSource(let slot): "slot.\(slot)"
        case .resetResults: "results.reset"
        default: "action.\(action)"
        }
    }

    static func title(for action: PresentationAction, in project: ProjectModel) -> String {
        switch action {
        case .startGroup(let group): "Gruppe «\(project.groupTitle(group))» starten"
        case .resetGroup(let group): "Gruppe «\(project.groupTitle(group))» zurücksetzen"
        case .toggleTimer(let timer): "Timer «\(project.timerTitle(timer))» stoppen / weiter"
        case .switchSource(let slot): "Quelle von «\(project.slotTitle(slot))» wechseln"
        case .resetResults: "Ergebnisse zurücksetzen"
        default: ""
        }
    }
}
