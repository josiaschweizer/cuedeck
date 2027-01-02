import SwiftUI

/// Changes the visible part of a picture: handles move the frame over the picture, dragging moves the picture.
final class ImageCropMode: BlockEditMode {
    let blockID: String
    let changeName = "Bildausschnitt ändern"
    private let media: [String: Data]

    init(blockID: String, media: [String: Data]) {
        self.blockID = blockID
        self.media = media
    }

    /// The hidden parts of the picture, dimmed.
    func overlay(for block: Block, in size: CGSize, onEnd: @escaping () -> Void) -> AnyView {
        guard let image = image(of: block) else { return AnyView(EmptyView()) }
        let picture = Self.pictureFrame(of: prepared(block)).rect(in: size)
        return AnyView(
            Image(decorative: image, scale: 1)
                .resizable()
                .opacity(0.35)
                .overlay { Rectangle().strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1) }
                .frame(width: picture.width, height: picture.height)
                .position(x: picture.midX, y: picture.midY)
                .allowsHitTesting(false))
    }

    /// The same picture with a frame and crop that describe exactly what can be seen now.
    func prepared(_ block: Block) -> Block {
        guard let image = image(of: block) else { return block }
        let placement = ImagePlacement(block, picture: CGSize(width: image.width, height: image.height))
        let visible = placement.visible
        let slide = BlockFrame.slideSize
        var result = block
        result.frame = BlockFrame(
            x: block.x + visible.minX / slide.width * 100, y: block.y + visible.minY / slide.height * 100,
            w: visible.width / slide.width * 100, h: visible.height / slide.height * 100)
        result[ImageProperties.self].crop = ImageCrop(
            x: (visible.minX - placement.picture.minX) / placement.picture.width * 100,
            y: (visible.minY - placement.picture.minY) / placement.picture.height * 100,
            w: visible.width / placement.picture.width * 100, h: visible.height / placement.picture.height * 100)
        return result
    }

    /// The frame stays where it is, the picture moves behind it.
    func moved(_ block: Block, dx: Double, dy: Double) -> Block {
        guard var crop = block[ImageProperties.self].crop else { return block }
        let picture = Self.pictureFrame(of: block)
        crop.x = min(max(crop.x - dx / picture.w * 100, 0), 100 - crop.w)
        crop.y = min(max(crop.y - dy / picture.h * 100, 0), 100 - crop.h)
        var result = block
        result[ImageProperties.self].crop = crop
        return result
    }

    /// The picture stays where it is, only the frame around it changes.
    func resized(_ block: Block, to frame: BlockFrame) -> Block {
        let picture = Self.pictureFrame(of: block)
        let (x, y) = (max(frame.x, picture.x), max(frame.y, picture.y))
        let (w, h) = (min(frame.maxX, picture.maxX) - x, min(frame.maxY, picture.maxY) - y)
        guard w > 0, h > 0 else { return block }
        var result = block
        result.frame = BlockFrame(x: x, y: y, w: w, h: h)
        result[ImageProperties.self].crop = ImageCrop(
            x: (x - picture.x) / picture.w * 100, y: (y - picture.y) / picture.h * 100, w: w / picture.w * 100,
            h: h / picture.h * 100)
        return result
    }

    private func image(of block: Block) -> CGImage? {
        block[ImageProperties.self].media.flatMap { MediaImages.image($0, data: media[$0]) }
    }

    /// The whole picture of a `prepared` block in percent of the slide.
    private static func pictureFrame(of block: Block) -> BlockFrame {
        guard let crop = block[ImageProperties.self].crop, crop.w > 0, crop.h > 0 else { return block.frame }
        let (w, h) = (block.w / crop.w * 100, block.h / crop.h * 100)
        return BlockFrame(x: block.x - crop.x / 100 * w, y: block.y - crop.y / 100 * h, w: w, h: h)
    }
}
