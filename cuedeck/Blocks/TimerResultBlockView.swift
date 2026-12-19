import SwiftUI

struct TimerResultBlockView: View {
    let block: Block
    @Environment(\.blockContext) private var context

    var body: some View {
        BlockText(text: text, block: block)
    }

    private var text: String {
        guard let id = block.timer, let seconds = context.result(id) else { return block.placeholder ?? "?:??" }
        return TimerStore.format(seconds)
    }
}
