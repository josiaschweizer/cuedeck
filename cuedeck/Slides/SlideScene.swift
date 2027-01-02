import Foundation

/// A slide on the projector, the presenter view or in a preview.
struct SlideScene: Equatable {
    /// A new one each time a slide is shown, so that both slides of a change can be on stage, even if they are the same.
    var id: Int
    var index: Int
    var blocks: [Block]
    var motion: SlideMotion
    /// Views of the blocks that came over from the slide before. They keep them, so a live picture goes on.
    private var views: [String: String] = [:]

    init(id: Int, index: Int, slide: Slide, position: SlideTimeline.Position = SlideTimeline.Position()) {
        self.id = id
        self.index = index
        blocks = slide.blocks
        motion = SlideMotion(timeline: slide.timeline, position: position)
    }

    /// Identity of a block's view on stage.
    func view(of block: String) -> String { views[block] ?? "\(id)/\(block)" }

    /// For a block that stays, although its slide is a new one.
    mutating func keepViews(of other: SlideScene, _ blocks: [(own: String, other: String)]) {
        for (own, block) in blocks { views[own] = other.view(of: block) }
    }

    /// Everything that is running has ended.
    var atRest: SlideScene {
        var scene = self
        scene.motion.position.startedAt = nil
        return scene
    }

    /// The blocks that can take part in a magic move: visible as a whole.
    fileprivate var candidates: [SlideChange.Candidate] {
        let looks = motion.looks(at: .distantPast)
        return blocks.compactMap { block in
            guard motion.timeline.layers(of: block).allSatisfy({ looks[block.id, $0.part].isVisible }) else {
                return nil
            }
            return SlideChange.Candidate(id: block.id, type: block.type, content: BlockRegistry.content(of: block))
        }
    }
}

/// A slide change that is running: from one scene to the one that follows.
struct SceneChange: Equatable {
    let from: SlideScene
    let plan: SlideChange
    /// Empty unless it is a magic move.
    let pairs: [SlideChange.Pair]
    /// nil as long as the new slide's picture is not ready.
    var startedAt: Double?
    /// Somebody pressed a key while it waited, so it shows the new slide as soon as possible.
    var isHurried = false

    /// Lets the blocks that both slides have keep their views.
    init(from: SlideScene, to scene: inout SlideScene, _ plan: SlideChange) {
        self.from = from
        self.plan = plan
        let (earlier, later) = plan.isBack ? (scene, from) : (from, scene)
        pairs = plan.isMagic ? SlideChange.pairs(earlier: earlier.candidates, later: later.candidates) : []
        let blending = pairs.filter { pair in
            guard let start = earlier.blocks.first(where: { $0.id == pair.earlier }),
                let end = later.blocks.first(where: { $0.id == pair.later })
            else { return false }
            return BlockRegistry.blend(start, end, 0.5) != nil
        }
        scene.keepViews(
            of: from,
            blending.map { plan.isBack ? (own: $0.earlier, other: $0.later) : (own: $0.later, other: $0.earlier) })
    }

    func progress(at date: Date) -> Double {
        guard let startedAt else { return plan.isBack ? 1 : 0 }
        return plan.progress(at: date.timeIntervalSinceReferenceDate - startedAt)
    }
}
