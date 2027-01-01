import AppKit
import SwiftUI

/// Draws slides with their blocks as the editor shows them: timers at 0:00, results and devices as placeholders.
enum DeckRenderer {
    static func jpegs(of indices: [Int], in document: CuedeckDocument, width: Int) async -> [Int: Data] {
        let context = BlockContext(slotLabels: document.project.sources.mapValues(\.label))
        var snapshotter: SlideSnapshotter?
        defer { snapshotter?.close() }
        var result: [Int: Data] = [:]
        for index in indices {
            let slide = document.project.slides[index]
            var picture: CGImage?
            if let data = document.picture(of: slide) {
                if SlideFormat(data) == .png {
                    picture = SlideFormat.bitmap(ofPNG: data, maxPixels: width)
                } else {
                    let renderer = snapshotter ?? SlideSnapshotter()
                    snapshotter = renderer
                    picture = await renderer.render(data, pixelWidth: width)
                }
            }
            result[index] = jpeg(
                picture: picture, background: document.surface(of: slide).color, blocks: slide.blocks,
                context: context, width: width)
        }
        return result
    }

    private static func jpeg(
        picture: CGImage?, background: Color, blocks: [Block], context: BlockContext, width: Int
    ) -> Data? {
        let stage = ZStack {
            picture == nil ? background : Color.black
            if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFit() }
            BlockOverlay(blocks: blocks)
        }
        .environment(\.blockContext, context)
        .frame(width: CGFloat(width), height: CGFloat(width) * 9 / 16)
        guard let image = ImageRenderer(content: stage).cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}
