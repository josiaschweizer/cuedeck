import Foundation
import Observation

/// Central state of all timers during a presentation. Projector, presenter view and every timer block read
/// from here, so they always show the same time. Running timers are never persisted; stopped times (results)
/// are handed to the document immediately through `onResultsChanged`.
@Observable
final class TimerStore {
    enum Phase: Equatable {
        case idle
        /// `startDate` schedules display updates; `startUptime` measures, because it is monotonic.
        case running(startDate: Date, startUptime: TimeInterval)
        case stopped(TimeInterval)
    }

    private(set) var timers: [String: TimerDef]
    private(set) var groups: [String: TimerGroup]
    private(set) var phases: [String: Phase] = [:]
    /// Stopped times in seconds, as in the presentation; nil means not stopped yet.
    private(set) var results: [String: Double?]

    @ObservationIgnored var onResultsChanged: (([String: Double?]) -> Void)?

    init(timers: [String: TimerDef], groups: [String: TimerGroup], results: [String: Double?]) {
        self.timers = timers
        self.groups = groups
        self.results = results
    }

    func phase(_ timer: String) -> Phase { phases[timer] ?? .idle }

    func isRunning(_ timer: String) -> Bool {
        if case .running = phase(timer) { return true }
        return false
    }

    func members(of group: String) -> [String] {
        timers.filter { $0.value.group == group }.map(\.key).sorted()
    }

    func isIdle(group: String) -> Bool {
        let ids = members(of: group)
        return !ids.isEmpty && ids.allSatisfy { phase($0) == .idle }
    }

    func isStopped(_ timer: String) -> Bool {
        if case .stopped = phase(timer) { return true }
        return false
    }

    func isActive(group: String) -> Bool {
        members(of: group).contains { phase($0) != .idle }
    }

    func elapsed(_ timer: String) -> TimeInterval {
        switch phase(timer) {
        case .idle: 0
        case .running(_, let startUptime): max(ProcessInfo.processInfo.systemUptime - startUptime, 0)
        case .stopped(let seconds): seconds
        }
    }

    func result(_ timer: String) -> Double? { results[timer] ?? nil }

    /// Starts every timer of the group that is at 0:00. A stopped group has to be reset first, so a stray
    /// key press after the race cannot wipe the displayed times.
    func start(group: String) {
        let date = Date()
        let uptime = ProcessInfo.processInfo.systemUptime
        for id in members(of: group) where phase(id) == .idle {
            phases[id] = .running(startDate: date, startUptime: uptime)
        }
    }

    func stop(_ timer: String) {
        guard isRunning(timer) else { return }
        let seconds = elapsed(timer)
        phases[timer] = .stopped(seconds)
        results[timer] = seconds
        onResultsChanged?(results)
    }

    /// The stop key stops a running timer and resumes a stopped one from its stopped time, e.g. after
    /// stopping too early. A resumed timer has no valid result until it is stopped again.
    func toggle(_ timer: String) {
        switch phase(timer) {
        case .running: stop(timer)
        case .stopped(let seconds): resume(timer, from: seconds)
        case .idle: break
        }
    }

    /// Resets the group's timers to 0:00. Saved results stay until a timer is stopped again
    /// or the results are reset explicitly.
    func reset(group: String) {
        for id in members(of: group) { phases[id] = nil }
    }

    func resetResults() {
        results = Dictionary(uniqueKeysWithValues: timers.keys.map { ($0, Double?.none) })
        onResultsChanged?(results)
    }

    /// Takes over timer definitions edited in the document.
    func update(timers newTimers: [String: TimerDef], groups newGroups: [String: TimerGroup]) {
        if newTimers != timers { timers = newTimers }
        if newGroups != groups { groups = newGroups }
    }

    /// Takes over results changed outside the presentation, e.g. a reset from the editor menu.
    func replaceResults(_ newResults: [String: Double?]) {
        if newResults != results { results = newResults }
    }

    /// m:ss without an upper limit, e.g. 0:07, 12:30, 75:03.
    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(max(seconds, 0).rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func resume(_ timer: String, from seconds: TimeInterval) {
        phases[timer] = .running(
            startDate: Date().addingTimeInterval(-seconds),
            startUptime: ProcessInfo.processInfo.systemUptime - seconds)
        results[timer] = Double?.none
        onResultsChanged?(results)
    }
}
