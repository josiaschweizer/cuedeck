import CoreGraphics

/// Where a picture lies in its block, in slide pixels relative to the block. Same rules as `image-placement.ts` in the
/// web version.
nonisolated struct ImagePlacement {
    /// The whole picture, also its hidden parts.
    let picture: CGRect
    /// What can be seen of it.
    let visible: CGRect

    init(_ block: Block, picture size: CGSize) {
        let properties = block[ImageProperties.self]
        let frame = CGSize(
            width: block.w / 100 * BlockFrame.slideSize.width, height: block.h / 100 * BlockFrame.slideSize.height)
        let crop = properties.crop ?? ImageCrop(x: 0, y: 0, w: 100, h: 100)
        let part = CGRect(
            x: crop.x / 100 * size.width, y: crop.y / 100 * size.height,
            width: max(crop.w / 100 * size.width, 1), height: max(crop.h / 100 * size.height, 1))
        let ratios = (frame.width / part.width, frame.height / part.height)
        let isFit = properties.fill == "fit"
        let scale = isFit ? min(ratios.0, ratios.1) : max(ratios.0, ratios.1)
        picture = CGRect(
            x: frame.width / 2 - part.midX * scale, y: frame.height / 2 - part.midY * scale,
            width: size.width * scale, height: size.height * scale)
        let shown = CGRect(
            x: (frame.width - part.width * scale) / 2, y: (frame.height - part.height * scale) / 2,
            width: part.width * scale, height: part.height * scale)
        visible = isFit ? shown : CGRect(origin: .zero, size: frame)
    }
}
