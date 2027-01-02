import AppKit
import SwiftUI

/// Draws slides with their blocks: timers at 0:00, results and devices as placeholders, animations at their end.
enum DeckRenderer {
    /// `step` shows the slides after that many clicks instead.
    static func jpegs(
        of indices: [Int], in document: CuedeckDocument, width: Int, step: Int? = nil
    ) async -> [Int: Data] {
        let context = BlockContext(
            media: document.assets, slotLabels: document.project.sources.mapValues(\.label))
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
                motion: motion(of: slide, step: step),
                context: context, width: width)
        }
        return result
    }

    private static func motion(of slide: Slide, step: Int?) -> SlideMotion? {
        guard let step else { return .final(of: slide) }
        let timeline = slide.timeline
        return SlideMotion(
            timeline: timeline, position: SlideTimeline.Position(step: min(max(step, 0), timeline.clicks)))
    }

    private static func jpeg(
        picture: CGImage?, background: Color, blocks: [Block], motion: SlideMotion?, context: BlockContext, width: Int
    ) -> Data? {
        let stage = ZStack {
            picture == nil ? background : Color.black
            if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFit() }
            BlockOverlay(blocks: blocks, motion: motion, dimsPicture: picture != nil)
        }
        .environment(\.blockContext, context)
        .frame(width: CGFloat(width), height: CGFloat(width) * 9 / 16)
        guard let image = ImageRenderer(content: stage).cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}
