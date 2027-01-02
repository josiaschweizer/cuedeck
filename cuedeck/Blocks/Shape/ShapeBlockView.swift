import SwiftUI

struct ShapeBlockView: View {
    let block: Block
    @Environment(\.slideScale) private var scale

    private var properties: ShapeProperties { block[ShapeProperties.self] }

    var body: some View {
        if properties.shape == "ellipse" {
            content(Ellipse())
        } else {
            content(RoundedRectangle(cornerRadius: max(properties.radius ?? 0, 0) * scale, style: .circular))
        }
    }

    private func content(_ shape: some InsettableShape) -> some View {
        ZStack {
            if let color = properties.color.flatMap(Color.init(hex:)) { shape.fill(color) }
            if let stroke = properties.stroke {
                shape.strokeBorder(stroke.shownColor, style: stroke.style(scale: scale))
            }
        }
    }
}
