import SwiftUI

/// Maps a block's `type` to its view. A new block type needs one view file and one entry here.
enum BlockRegistry {
    private static let builders: [String: (Block) -> AnyView] = [
        "timer": { AnyView(TimerBlockView(block: $0)) },
        "timerResult": { AnyView(TimerResultBlockView(block: $0)) },
        "screen": { AnyView(ScreenBlockView(block: $0)) },
    ]

    /// Unknown types render nothing instead of failing, so a file from a newer version still presents.
    static func view(for block: Block) -> AnyView {
        builders[block.type]?(block) ?? AnyView(EmptyView())
    }
}
