import Foundation

/// How one slide replaces another over time, and which blocks belong together in a magic move. Knows blocks only by
/// their shared fields. Same rules as `slide-change.ts` in the web version; both are tested with
/// docs/transition-cases.json.
///
/// "Earlier" and "later" stand for the order in the presentation. Going back plays the later slide's transition
/// backwards, so everything is described by one progress from 0 (earlier) to 1 (later).
nonisolated struct SlideChange: Equatable {
    static let effects = ["none", "fade", "push", "cover", "wipe", "magic"]

    let effect: String
    let direction: String
    let curve: String
    /// Seconds.
    let duration: Double
    let isBack: Bool

    /// The transition belongs to the later slide. Without one, the presentation's cross-fade is used.
    init(_ transition: SlideTransition?, fadeMs: Double, isBack: Bool = false) {
        let effect = transition?.effect ?? "fade"
        self.effect = Self.effects.contains(effect) ? effect : "fade"
        direction = transition?.direction ?? "right"
        curve = transition?.curve ?? "easeInOut"
        duration = self.effect == "none" ? 0 : max(transition?.durationMs ?? fadeMs, 0) / 1000
        self.isBack = isBack
    }

    var isMagic: Bool { effect == "magic" }

    /// `time` is in seconds from the start. Goes a little beyond 1 with a spring.
    func progress(at time: Double) -> Double {
        let value =
            if time >= duration { 1.0 } else if time <= 0 { 0.0 } else {
                SlideTimeline.eased(time / duration, curve)
            }
        return isBack ? 1 - value : value
    }

    // MARK: - Slides

    /// Where a whole slide is. The later slide lies above the earlier one.
    struct Pane: Equatable {
        /// Percent of the stage.
        var dx = 0.0
        var dy = 0.0
        /// Of the picture or background.
        var opacity = 1.0
        /// Of the blocks that do not move over to the other slide.
        var blockOpacity = 1.0
        /// The visible part in percent of the slide.
        var visible = Area()
    }

    struct Area: Equatable {
        var x = 0.0
        var y = 0.0
        var w = 100.0
        var h = 100.0
    }

    func panes(at progress: Double) -> (earlier: Pane, later: Pane) {
        let p = min(max(progress, 0), 1)
        let away = 100 * (1 - p)
        let (x, y): (Double, Double) =
            switch direction {
            case "left": (-1, 0)
            case "top": (0, -1)
            case "bottom": (0, 1)
            default: (1, 0)
            }
        switch effect {
        case "push":
            return (Pane(dx: -x * 100 * p, dy: -y * 100 * p), Pane(dx: x * away, dy: y * away))
        case "cover":
            return (Pane(), Pane(dx: x * away, dy: y * away))
        case "wipe":
            return (
                Pane(),
                Pane(
                    visible: Area(
                        x: x > 0 ? away : 0, y: y > 0 ? away : 0, w: x == 0 ? 100 : 100 * p, h: y == 0 ? 100 : 100 * p))
            )
        case "magic":
            return (Pane(blockOpacity: 1 - p), Pane(opacity: p, blockOpacity: p))
        default:
            return (Pane(), Pane(opacity: p, blockOpacity: p))
        }
    }

    // MARK: - Magic move

    /// A visible block as far as matching needs it.
    struct Candidate {
        var id: String
        var type: String
        /// What the block shows, regardless of place and look; nil if that says nothing.
        var content: String?
    }

    struct Pair: Equatable {
        var earlier: String
        var later: String
    }

    /// Blocks with the same id and type belong together. Of the others those with the same content, if there is only
    /// one of them on either slide.
    static func pairs(earlier: [Candidate], later: [Candidate]) -> [Pair] {
        let sameID = later.filter { block in earlier.contains { $0.id == block.id && $0.type == block.type } }
        let matched = Set(sameID.map(\.id))
        let restEarlier = earlier.filter { !matched.contains($0.id) }
        let restLater = later.filter { !matched.contains($0.id) }
        func twins(of block: Candidate, in blocks: [Candidate]) -> [Candidate] {
            blocks.filter { $0.type == block.type && $0.content == block.content }
        }
        return later.compactMap { block in
            if matched.contains(block.id) { return Pair(earlier: block.id, later: block.id) }
            guard block.content != nil, twins(of: block, in: restLater).count == 1,
                case let twins = twins(of: block, in: restEarlier), twins.count == 1
            else { return nil }
            return Pair(earlier: twins[0].id, later: block.id)
        }
    }

    enum Entry: Equatable {
        case earlier(String)
        case later(String)
        case pair(Pair)
    }

    /// Everything in a magic move from back to front: the later slide's order, with blocks that only the earlier one has
    /// right above the block they followed there.
    static func order(earlier: [String], later: [String], pairs: [Pair]) -> [Entry] {
        var following: [String?: [Entry]] = [:]
        var anchor: String?
        for id in earlier {
            if let pair = pairs.first(where: { $0.earlier == id }) {
                anchor = pair.later
            } else {
                following[anchor, default: []].append(.earlier(id))
            }
        }
        return (following[nil] ?? [])
            + later.flatMap { id in
                [pairs.first { $0.later == id }.map(Entry.pair) ?? .later(id)] + (following[id] ?? [])
            }
    }

    /// The later block on its way from the earlier one: place, size, rotation and opacity.
    static func blend(_ earlier: Block, _ later: Block, _ progress: Double) -> Block {
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * progress }
        var block = later
        // The center moves, so that a rotated block that grows stays on its way.
        block.w = max(between(earlier.w, later.w), 0)
        block.h = max(between(earlier.h, later.h), 0)
        block.x = between(earlier.x + earlier.w / 2, later.x + later.w / 2) - block.w / 2
        block.y = between(earlier.y + earlier.h / 2, later.y + later.h / 2) - block.h / 2
        if earlier.rotation != nil || later.rotation != nil {
            let start = earlier.rotation ?? 0
            // The shorter way around.
            block.rotation = start + ((later.rotation ?? 0) - start).remainder(dividingBy: 360) * progress
        }
        if earlier.opacity != nil || later.opacity != nil {
            block.opacity = min(max(between(earlier.opacity ?? 1, later.opacity ?? 1), 0), 1)
        }
        return block
    }

    static func blend(
        _ earlier: SlideTimeline.Look, _ later: SlideTimeline.Look, _ progress: Double
    )
        -> SlideTimeline.Look
    {
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * progress }
        return SlideTimeline.Look(
            opacity: min(max(between(earlier.opacity, later.opacity), 0), 1), dx: between(earlier.dx, later.dx),
            dy: between(earlier.dy, later.dy), scale: max(between(earlier.scale, later.scale), 0))
    }
}
