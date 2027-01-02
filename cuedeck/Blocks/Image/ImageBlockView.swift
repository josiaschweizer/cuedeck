import SwiftUI

struct ImageBlockView: View {
    let block: Block
    @Environment(\.blockContext) private var context
    @Environment(\.slideScale) private var scale

    private var properties: ImageProperties { block[ImageProperties.self] }

    var body: some View {
        if let path = properties.media, let image = MediaImages.image(path, data: context.media[path]) {
            let placement = ImagePlacement(block, picture: CGSize(width: image.width, height: image.height))
            let radius = max(properties.radius ?? 0, 0) * scale
            GeometryReader { _ in
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: placement.picture.width * scale, height: placement.picture.height * scale)
                    .offset(
                        x: (placement.picture.minX - placement.visible.minX) * scale,
                        y: (placement.picture.minY - placement.visible.minY) * scale
                    )
                    .frame(
                        width: placement.visible.width * scale, height: placement.visible.height * scale,
                        alignment: .topLeading
                    )
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
                    .offset(x: placement.visible.minX * scale, y: placement.visible.minY * scale)
            }
        } else {
            ZStack {
                Color.gray.opacity(0.3)
                Image(systemName: "photo").font(.system(size: 60 * scale)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}
