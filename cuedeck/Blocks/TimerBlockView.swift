import SwiftUI

struct TimerBlockView: View {
    let block: Block
    @Environment(\.blockContext) private var context

    var body: some View {
        if let timers = context.timers, let id = block.timer {
            switch timers.phase(id) {
            case .idle:
                BlockText(text: TimerStore.format(0), block: block)
            case .stopped(let seconds):
                BlockText(text: TimerStore.format(seconds), block: block)
            case .running(let startDate, _):
                // Ticks just after each full second since the start, so the displayed second never lags.
                TimelineView(.periodic(from: startDate.addingTimeInterval(0.02), by: 1)) { _ in
                    BlockText(text: TimerStore.format(timers.elapsed(id)), block: block)
                }
            }
        } else {
            BlockText(text: TimerStore.format(0), block: block)
        }
    }

    nonisolated static func configure(_ block: inout Block, in project: inout ProjectModel) {
        block.timer = project.firstOrNewTimer()
        block.style = TextStyle(
            font: "Geist Mono", weight: "medium", letterSpacing: -2, size: 72, color: "#FFFFFF", align: "center")
    }
}
