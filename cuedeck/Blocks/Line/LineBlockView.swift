import SwiftUI

struct LineBlockView: View {
    let block: Block
    @Environment(\.slideScale) private var scale

    var body: some View {
        let stroke = block[LineProperties.self].stroke
        let line = LineGeometry(block)
        // A straight line has no width or height, and an empty view is not drawn.
        let margin = max(stroke.shownWidth, 1) * scale
        let transform = CGAffineTransform(translationX: margin, y: margin).scaledBy(x: scale, y: scale)
        ZStack {
            Path { path in
                path.move(to: line.lineStart)
                path.addLine(to: line.lineEnd)
            }
            .applying(transform)
            .stroke(stroke.shownColor, style: stroke.style(scale: scale))
            Path { path in
                for head in line.heads {
                    path.addLines(head)
                    path.closeSubpath()
                }
            }
            .applying(transform)
            .fill(stroke.shownColor)
        }
        .padding(-margin)
    }
}
