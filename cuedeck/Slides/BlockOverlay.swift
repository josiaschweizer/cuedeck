import SwiftUI

/// Live layer above the slide picture. Positions are percentages of the stage, so blocks line up at any size.
struct BlockOverlay: View {
    let blocks: [Block]
    /// nil shows the blocks as they were designed.
    var motion: SlideMotion?
    var dimsPicture = false

    private struct Item: Identifiable {
        let block: Block
        let layer: SlideTimeline.Layer
        var id: SlideTimeline.Layer { layer }
    }

    private var items: [Item] {
        blocks.flatMap { block in
            (motion?.timeline.layers(of: block) ?? [SlideTimeline.Layer(element: block.id)])
                .map { Item(block: block, layer: $0) }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let items = items
            // Blocks keep their views all the time, so a live picture goes on while its frame moves.
            TimelineView(.animation(paused: motion?.isRunning != true)) { timeline in
                let looks = motion?.looks(at: timeline.date) ?? SlideTimeline.Looks()
                // Without the stack, the timeline would place the blocks below each other.
                ZStack {
                    if dimsPicture { Color.black.opacity(looks.shade) }
                    ForEach(items) { item in
                        BlockLayer(
                            block: item.block, part: item.layer.part, look: looks[item.block.id, item.layer.part],
                            sharpness: motion?.timeline.largestScale(of: item.block.id) ?? 1, size: geo.size)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
