import SwiftUI

/// Maps a block's `type` to its view and palette entry. A new block type needs one view file and one entry here.
enum BlockRegistry {
    static let types: [BlockType] = [
        BlockType(
            id: "timer", title: "Timer", systemImage: "stopwatch", defaultSize: CGSize(width: 400, height: 84),
            configure: TimerBlockView.configure, makeView: { AnyView(TimerBlockView(block: $0)) }),
        BlockType(
            id: "timerResult", title: "Ergebnis", systemImage: "flag.checkered",
            defaultSize: CGSize(width: 400, height: 160),
            configure: TimerResultBlockView.configure, makeView: { AnyView(TimerResultBlockView(block: $0)) }),
        BlockType(
            id: "screen", title: "Bildschirm", systemImage: "iphone", defaultSize: CGSize(width: 348, height: 748),
            configure: ScreenBlockView.configure, makeView: { AnyView(ScreenBlockView(block: $0)) }),
    ]

    static func type(_ id: String) -> BlockType? {
        types.first { $0.id == id }
    }

    /// Unknown types render nothing instead of failing, so a file from a newer version still presents.
    static func view(for block: Block) -> AnyView {
        type(block.type)?.makeView(block) ?? AnyView(EmptyView())
    }
}
