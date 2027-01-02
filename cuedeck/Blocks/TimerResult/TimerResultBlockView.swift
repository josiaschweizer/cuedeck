import SwiftUI

struct TimerResultBlockView: View {
    let block: Block
    @Environment(\.blockContext) private var context

    private var properties: TimerResultProperties { block[TimerResultProperties.self] }

    var body: some View {
        BlockText(text: text, style: properties.style, blockHeight: block.h)
    }

    private var text: String {
        guard let id = properties.timer, let seconds = context.result(id) else {
            return properties.placeholder ?? TimerResultProperties.standardPlaceholder
        }
        return TimerStore.format(seconds)
    }
}
