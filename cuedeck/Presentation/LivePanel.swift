import SwiftUI

/// Timers and source slots at a glance for the presenter, so a missing iPhone is noticed before slide 2.
struct LivePanel: View {
    let timers: TimerStore
    let sources: SourceHub

    var body: some View {
        if !timers.timers.isEmpty || !sources.slots.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(timers.timers.keys.sorted(), id: \.self) { id in
                    LabeledContent(label(for: id)) { timerText(id) }
                }
                ForEach(sources.slots.keys.sorted(), id: \.self) { slot in
                    sourceRow(slot)
                }
            }
            .font(.title3)
            .monospacedDigit()
        }
    }

    private func label(for timer: String) -> String {
        let label = timers.timers[timer]?.label ?? ""
        return label.isEmpty ? timer : label
    }

    @ViewBuilder
    private func timerText(_ id: String) -> some View {
        switch timers.phase(id) {
        case .idle:
            Text(timers.result(id).map { "0:00 (zuletzt \(TimerStore.format($0)))" } ?? "0:00")
                .foregroundStyle(.secondary)
        case .running(let startDate, _):
            TimelineView(.periodic(from: startDate.addingTimeInterval(0.02), by: 1)) { _ in
                Text(TimerStore.format(timers.elapsed(id))).foregroundStyle(.green)
            }
        case .stopped(let seconds):
            Text(TimerStore.format(seconds)).bold()
        }
    }

    private func sourceRow(_ slot: String) -> some View {
        let state = sources.state(of: slot)
        let label = sources.slots[slot]?.label ?? ""
        return VStack(alignment: .leading, spacing: 1) {
            Label(label.isEmpty ? slot : label, systemImage: state == .connected ? "iphone" : "iphone.slash")
                .foregroundStyle(state == .connected ? Color.primary : Color.orange)
            Text(detail(for: slot, state: state))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func detail(for slot: String, state: SourceState) -> String {
        guard let ref = sources.activeRef(for: slot) else { return "keine Quelle definiert" }
        var parts: [String] = []
        if sources.usesFallback(slot) { parts.append("Ersatzquelle") }
        parts.append(ref.type == "window" ? "Fenster" : "USB")
        parts.append(state.rawValue)
        if let detail = sources.feed(for: slot)?.detail, !detail.isEmpty, state != .connecting {
            parts.append(detail)
        }
        return parts.joined(separator: " · ")
    }
}
