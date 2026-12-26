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

    /// Slots in natural id order ("slot2" before "slot10"); position N shows "Gerät N".
    var sortedSlotIDs: [String] {
        sources.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// 1-based device number of a source slot, or nil if the slot does not exist.
    func deviceNumber(ofSlot id: String) -> Int? {
        sortedSlotIDs.firstIndex(of: id).map { $0 + 1 }
    }

    func slotTitle(_ id: String) -> String {
        deviceNumber(ofSlot: id).map { "Gerät \($0)" } ?? id
    }
}
