import AppKit
import SwiftUI

/// Text of timer and result blocks, styled from the block's `style`. Sizes are slide pixels (1920 wide)
/// and scale with the stage, so the editor, projector and previews look the same.
struct BlockText: View {
    let text: String
    let style: TextStyle
    /// In percent of the slide.
    let blockHeight: Double
    @Environment(\.slideScale) private var scale

    var body: some View {
        Text(text)
            .font(Font(BlockFont.resolve(family: style.font, weight: style.weight, size: size)))
            .tracking(size * CGFloat(style.letterSpacing ?? 0) / 100)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private var size: CGFloat {
        // Without an explicit size the text fills about three quarters of the block height.
        let pixels = style.size ?? blockHeight / 100 * 1080 * 0.75
        return max(CGFloat(pixels) * scale, 1)
    }

    private var color: Color {
        style.color.flatMap(Color.init(hex:)) ?? .white
    }

    private var alignment: Alignment {
        switch style.align {
        case "left": .leading
        case "right": .trailing
        default: .center
        }
    }
}
