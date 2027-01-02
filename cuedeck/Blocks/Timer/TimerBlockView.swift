import SwiftUI

struct TimerBlockView: View {
    let block: Block
    @Environment(\.blockContext) private var context

    private var properties: TimerProperties { block[TimerProperties.self] }

    var body: some View {
        if let timers = context.timers, let id = properties.timer {
            switch timers.phase(id) {
            case .idle:
                BlockText(text: TimerStore.format(0), style: properties.style, blockHeight: block.h)
            case .stopped(let seconds):
                BlockText(text: TimerStore.format(seconds), style: properties.style, blockHeight: block.h)
            case .running(let startDate, _):
                // Ticks just after each full second since the start, so the displayed second never lags.
                TimelineView(.periodic(from: startDate.addingTimeInterval(0.02), by: 1)) { _ in
                    BlockText(
                        text: TimerStore.format(timers.elapsed(id)), style: properties.style, blockHeight: block.h)
                }
            }
        } else {
            BlockText(text: TimerStore.format(0), style: properties.style, blockHeight: block.h)
        }
    }
}
