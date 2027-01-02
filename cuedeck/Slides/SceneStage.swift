import SwiftUI

/// The stage of a presentation: a slide with its blocks, and during a change both slides. All pictures and blocks lie in
/// one flat list instead of one view per slide, so that a block can move over to the next slide without a new view.
struct SceneStage: View {
    let images: SlideImageCache
    /// nil is black.
    let scene: SlideScene?
    var change: SceneChange?
    /// Slides to render ahead of time.
    var prefetch: [Int] = []

    var body: some View {
        ZStack {
            Color.black
            if let scene {
                GeometryReader { geo in
                    TimelineView(.animation(paused: change?.startedAt == nil && !scene.motion.isRunning)) { timeline in
                        ZStack {
                            ForEach(items(of: scene, at: timeline.date)) { view(of: $0, size: geo.size) }
                        }
                    }
                }
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipped()
        .allowsHitTesting(false)
    }

    private struct Item: Identifiable {
        enum Content {
            case picture(Int, shade: Double)
            case block(Block, part: Int?, SlideTimeline.Look, sharpness: Double)
        }
        let id: String
        let content: Content
        let pane: SlideChange.Pane
    }

    @ViewBuilder
    private func view(of item: Item, size: CGSize) -> some View {
        switch item.content {
        case .picture(let index, let shade):
            ZStack {
                if let color = images.color(of: index) {
                    color
                } else {
                    SlideBitmapView(cache: images, index: index, prefetch: index == scene?.index ? prefetch : [])
                    Color.black.opacity(shade)
                }
            }
            .frame(width: size.width, height: size.height)
            .opacity(item.pane.opacity)
            .placed(on: item.pane, size: size)
        case .block(let block, let part, let look, let sharpness):
            BlockLayer(block: block, part: part, look: look, sharpness: sharpness, pane: item.pane, size: size)
        }
    }

    // MARK: - What is on stage

    private func items(of scene: SlideScene, at date: Date) -> [Item] {
        let looks = scene.motion.looks(at: date)
        guard let change else {
            return [picture(of: scene, looks, SlideChange.Pane())]
                + scene.blocks.flatMap { layers(of: $0, in: scene, looks, SlideChange.Pane()) }
        }
        let progress = change.progress(at: date)
        let panes = change.plan.panes(at: progress)
        let (earlier, later) = change.plan.isBack ? (scene, change.from) : (change.from, scene)
        let earlierLooks = earlier.motion.looks(at: date)
        let laterLooks = later.motion.looks(at: date)
        let pictures = [picture(of: earlier, earlierLooks, panes.earlier), picture(of: later, laterLooks, panes.later)]
        let earlierBlocks = Dictionary(earlier.blocks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let laterBlocks = Dictionary(later.blocks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard change.plan.isMagic else {
            return [pictures[0]] + earlier.blocks.flatMap { layers(of: $0, in: earlier, earlierLooks, panes.earlier) }
                + [pictures[1]] + later.blocks.flatMap { layers(of: $0, in: later, laterLooks, panes.later) }
        }
        let order = SlideChange.order(
            earlier: earlier.blocks.map(\.id), later: later.blocks.map(\.id), pairs: change.pairs)
        return pictures
            + order.flatMap { entry -> [Item] in
                switch entry {
                case .earlier(let id):
                    return earlierBlocks[id].map { layers(of: $0, in: earlier, earlierLooks, panes.earlier) } ?? []
                case .later(let id):
                    return laterBlocks[id].map { layers(of: $0, in: later, laterLooks, panes.later) } ?? []
                case .pair(let pair):
                    guard let start = earlierBlocks[pair.earlier], let end = laterBlocks[pair.later] else { return [] }
                    return moving(
                        (start, earlier, earlierLooks), (end, later, laterLooks), progress, panes)
                }
            }
    }

    private func picture(of scene: SlideScene, _ looks: SlideTimeline.Looks, _ pane: SlideChange.Pane) -> Item {
        Item(id: "\(scene.id)", content: .picture(scene.index, shade: looks.shade), pane: pane)
    }

    private func layers(
        of block: Block, in scene: SlideScene, _ looks: SlideTimeline.Looks, _ pane: SlideChange.Pane
    ) -> [Item] {
        let timeline = scene.motion.timeline
        return timeline.layers(of: block).map { layer in
            Item(
                id: scene.view(of: block.id) + (layer.part.map { "#\($0)" } ?? ""),
                content: .block(
                    block, part: layer.part, looks[block.id, layer.part], sharpness: timeline.largestScale(of: block.id)
                ),
                pane: pane)
        }
    }

    private typealias Side = (block: Block, scene: SlideScene, looks: SlideTimeline.Looks)

    /// A block that both slides have: one view on its way, or two that fade into each other on the same way.
    private func moving(
        _ earlier: Side, _ later: Side, _ progress: Double,
        _ panes: (earlier: SlideChange.Pane, later: SlideChange.Pane)
    ) -> [Item] {
        func look(_ side: Side) -> SlideTimeline.Look {
            side.looks[side.block.id, side.scene.motion.timeline.layers(of: side.block).first?.part]
        }
        func sharpness(_ side: Side) -> Double { side.scene.motion.timeline.largestScale(of: side.block.id) }
        let look = SlideChange.blend(look(earlier), look(later), progress)
        let (start, end) = (earlier.scene.view(of: earlier.block.id), later.scene.view(of: later.block.id))
        let sharp = max(sharpness(earlier), sharpness(later))
        if start == end, let block = BlockRegistry.blend(earlier.block, later.block, progress) {
            return [
                Item(
                    id: start, content: .block(block, part: nil, look, sharpness: sharp), pane: SlideChange.Pane())
            ]
        }
        let way = SlideChange.blend(earlier.block, later.block, progress)
        return [(earlier, start, panes.earlier), (later, end, panes.later)].map { side, id, pane in
            var block = side.block
            block.x = way.x + (way.w - block.w) / 2
            block.y = way.y + (way.h - block.h) / 2
            block.rotation = way.rotation
            block.opacity = way.opacity
            var look = look
            // Its own size scaled to about the size on the way, so that a text does not wrap anew.
            look.scale *= (max(way.w, 1) * max(way.h, 1) / (max(block.w, 1) * max(block.h, 1))).squareRoot()
            return Item(id: id, content: .block(block, part: nil, look, sharpness: sharp), pane: pane)
        }
    }
}
