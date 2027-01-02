import SwiftUI

/// A block, or one part of it, as it looks at the moment.
struct BlockLayer: View {
    let block: Block
    var part: Int?
    var look = SlideTimeline.Look()
    /// Blocks that grow are drawn at their largest size and shown smaller before.
    var sharpness = 1.0
    /// The slide the block is on.
    var pane = SlideChange.Pane()
    let size: CGSize

    /// Arrow heads and long texts reach out of the frame: a little along the way, far across it. In slide pixels.
    private static let margin: CGFloat = 24
    private static let sideMargin: CGFloat = 4000

    var body: some View {
        let scale = size.width / BlockFrame.slideSize.width * sharpness
        let width = max(size.width * block.w / 100 * sharpness, 0)
        let height = max(size.height * block.h / 100 * sharpness, 0)
        BlockContent(block: block, part: part)
            .frame(width: width, height: height)
            .environment(\.slideScale, scale)
            .visibleArea(
                revealed(CGSize(width: width, height: height), scale), of: CGSize(width: width, height: height)
            )
            .scaleEffect(look.scale / sharpness)
            .rotationEffect(.degrees(block.rotation ?? 0))
            .opacity(look.isVisible ? (block.opacity ?? 1) * look.opacity * pane.blockOpacity : 0)
            .position(
                x: size.width * (block.x + block.w / 2 + look.dx) / 100,
                y: size.height * (block.y + block.h / 2 + look.dy) / 100
            )
            .frame(width: size.width, height: size.height)
            .placed(on: pane, size: size)
    }

    /// What is uncovered while the block appears or disappears by wiping.
    private func revealed(_ size: CGSize, _ scale: CGFloat) -> CGRect {
        let frame = CGRect(origin: .zero, size: size)
        let all = frame.insetBy(dx: -Self.sideMargin * scale, dy: -Self.sideMargin * scale)
        guard let reveal = look.reveal else { return all }
        let margin = Self.margin * scale
        var shown = all
        if reveal.edge == "top" || reveal.edge == "bottom" {
            shown.size.height = (size.height + 2 * margin) * reveal.amount
            shown.origin.y = reveal.edge == "top" ? -margin : size.height + margin - shown.height
        } else {
            shown.size.width = (size.width + 2 * margin) * reveal.amount
            shown.origin.x = reveal.edge == "right" ? size.width + margin - shown.width : -margin
        }
        return shown
    }

    /// Its own view, so that SwiftUI does not draw the block again while only its look changes.
    private struct BlockContent: View {
        let block: Block
        let part: Int?

        var body: some View { BlockRegistry.view(for: block, part: part) }
    }
}

extension View {
    /// Moves and cuts off something that covers the stage, like the slide it is on.
    func placed(on pane: SlideChange.Pane, size: CGSize) -> some View {
        visibleArea(
            CGRect(
                x: size.width * pane.visible.x / 100, y: size.height * pane.visible.y / 100,
                width: size.width * pane.visible.w / 100, height: size.height * pane.visible.h / 100), of: size
        )
        .offset(x: size.width * pane.dx / 100, y: size.height * pane.dy / 100)
    }

    /// Cuts a view of a known size off at a rectangle. A plain frame instead of a shape, which would need a mask, so it
    /// can stay there all the time and a live picture inside keeps its view.
    fileprivate func visibleArea(_ area: CGRect, of size: CGSize) -> some View {
        offset(x: -area.minX, y: -area.minY)
            .frame(width: max(area.width, 0), height: max(area.height, 0), alignment: .topLeading)
            .clipped()
            .offset(x: area.minX, y: area.minY)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}
