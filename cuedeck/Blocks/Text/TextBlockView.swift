import SwiftUI

struct TextBlockView: View {
    let block: Block
    /// The only part that is drawn; nil draws all of them.
    var part: Int?
    @Environment(\.slideScale) private var scale

    var body: some View {
        let layout = TextLayout(block)
        // A canvas cuts off at its edges, but long texts and slanted letters may reach out of the block.
        let margin = layout.size.height + layout.textHeight + 40
        GeometryReader { _ in
            Canvas { context, _ in
                context.withCGContext { context in
                    context.translateBy(x: margin * scale, y: margin * scale)
                    layout.draw(in: context, scale: scale, part: part)
                }
            }
            .frame(
                width: (layout.size.width + 2 * margin) * scale, height: (layout.size.height + 2 * margin) * scale
            )
            .offset(x: -margin * scale, y: -margin * scale)
        }
    }
}
