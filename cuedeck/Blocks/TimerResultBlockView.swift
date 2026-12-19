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

    nonisolated static func configure(_ block: inout Block, in project: inout ProjectModel) {
        block.timer = project.firstOrNewTimer()
        block.placeholder = "?:??"
        block.style = TextStyle(
            font: "Geist Mono", weight: "light", letterSpacing: -3, size: 120, color: "#FFFFFF", align: "center")
    }
}
