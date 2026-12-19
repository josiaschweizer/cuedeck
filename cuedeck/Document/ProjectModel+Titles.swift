import Foundation

/// Labels for the UI; an empty label falls back to the id.
nonisolated extension ProjectModel {
    func groupTitle(_ id: String) -> String {
        let label = timerGroups[id]?.label ?? ""
        return label.isEmpty ? id : label
    }

    func timerTitle(_ id: String) -> String {
        let label = timers[id]?.label ?? ""
        return label.isEmpty ? id : label
    }

    func slotTitle(_ id: String) -> String {
        let label = sources[id]?.label ?? ""
        return label.isEmpty ? id : label
    }
}
