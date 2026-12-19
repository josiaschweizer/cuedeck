import Foundation

/// Creating timers, groups and source slots from the editor. New items get readable ids ("timer2") because ids
/// appear in project.json and block references.
nonisolated extension ProjectModel {
    @discardableResult
    mutating func addGroup() -> String {
        let id = Self.uniqueID("group", in: timerGroups)
        timerGroups[id] = TimerGroup(label: "Gruppe \(timerGroups.count + 1)")
        return id
    }

    @discardableResult
    mutating func addTimer(group: String? = nil) -> String {
        let groupID = group ?? timerGroups.keys.sorted().first ?? addGroup()
        let id = Self.uniqueID("timer", in: timers)
        timers[id] = TimerDef(label: "Timer \(timers.count + 1)", group: groupID)
        if results[id] == nil { results[id] = Double?.none }
        return id
    }

    @discardableResult
    mutating func addSlot() -> String {
        let id = Self.uniqueID("slot", in: sources)
        sources[id] = SourceSlot(label: "iPhone \(sources.count + 1)", sources: [SourceRef(type: "usb")])
        return id
    }

    /// The first timer by id, or a new one (with a new group) if the project has none yet.
    mutating func firstOrNewTimer() -> String {
        timers.keys.sorted().first ?? addTimer()
    }

    mutating func firstOrNewSlot() -> String {
        sources.keys.sorted().first ?? addSlot()
    }

    /// Removes a timer and its result. Blocks keep the reference and show "0:00" / the placeholder.
    mutating func removeTimer(_ id: String) {
        timers[id] = nil
        results[id] = nil
    }
}
