import Foundation

/// The animation steps of a slide in time: which run together, how every block looks at any moment, and what "next" and
/// "back" do. Knows blocks only by their id and shared fields. Same rules as `slide-timeline.ts` in the web version; both
/// are tested with docs/animation-cases.json.
///
/// Steps form groups. Group 0 runs when the slide appears; each step started by a click opens another one.
nonisolated struct SlideTimeline: Equatable {
    struct Step: Equatable {
        var animation: SlideAnimation
        /// Which part of the element; nil is all of it.
        var part: Int?
        /// Seconds from the start of the group.
        var start = 0.0
        var end = 0.0
    }

    /// An element, or one part of it if its parts are animated separately.
    struct Layer: Hashable {
        var element: String
        var part: Int?
    }

    private(set) var groups: [[Step]] = [[]]
    private let blocks: [Block]
    /// Number of parts of the elements whose parts are animated separately.
    private let parts: [String: Int]

    private static let kinds: Set = ["in", "out", "change", "emphasis"]
    /// Blocks that are dimmed keep this much of their opacity.
    static let dimmedOpacity = 0.25

    /// `partCount` tells how many parts a block has that can appear one by one.
    init(_ animations: [SlideAnimation], blocks: [Block], partCount: (Block) -> Int = { _ in 1 }) {
        let byID = Dictionary(blocks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var parts: [String: Int] = [:]
        for step in animations where step.byPart && step.kind == "in" {
            if let block = byID[step.element], case let count = partCount(block), count > 1 { parts[block.id] = count }
        }
        self.blocks = blocks
        self.parts = parts
        for animation in animations {
            let isClick = !["withPrevious", "afterPrevious"].contains(animation.trigger)
            if isClick { groups.append([]) }
            guard byID[animation.element] != nil, Self.kinds.contains(animation.kind) else { continue }
            guard animation.byPart, animation.kind == "in", let count = parts[animation.element] else {
                groups[groups.count - 1].append(Step(animation: animation))
                continue
            }
            for part in 0..<count {
                if part > 0, isClick { groups.append([]) }
                var single = animation
                if part > 0, !isClick { single.trigger = "afterPrevious" }
                groups[groups.count - 1].append(Step(animation: single, part: part))
            }
        }
        groups = [groups[0]] + groups.dropFirst().filter { !$0.isEmpty }
        for group in groups.indices { setTimes(in: group) }
    }

    private mutating func setTimes(in group: Int) {
        var base = 0.0
        var latestEnd = 0.0
        for index in groups[group].indices {
            let animation = groups[group][index].animation
            if animation.trigger == "afterPrevious" { base = latestEnd }
            let start = base + max(animation.delayMs, 0) / 1000
            groups[group][index].start = start
            groups[group][index].end = start + max(animation.durationMs, 0) / 1000
            latestEnd = max(latestEnd, groups[group][index].end)
        }
    }

    // MARK: - Going through the steps

    /// Number of clicks the slide needs before the next one.
    var clicks: Int { groups.count - 1 }

    /// Where a slide is: the last group that was started, and when. Times are seconds of any clock.
    struct Position: Equatable {
        var step = 0
        /// nil once the group has ended.
        var startedAt: Double?
    }

    /// Everything has happened.
    var end: Position { Position(step: clicks) }

    func start(at time: Double) -> Position {
        Position(step: 0, startedAt: duration(of: 0) > 0 ? time : nil)
    }

    func isRunning(_ position: Position, at time: Double) -> Bool {
        position.startedAt.map { time < $0 + duration(of: position.step) } ?? false
    }

    /// A running step is finished first; nil means that the next slide follows.
    func next(after position: Position, at time: Double) -> Position? {
        if isRunning(position, at: time) { return Position(step: position.step) }
        guard position.step < clicks else { return nil }
        let step = position.step + 1
        return Position(step: step, startedAt: duration(of: step) > 0 ? time : nil)
    }

    /// The state before the last step; nil means that the previous slide follows.
    func previous(before position: Position) -> Position? {
        position.step > 0 ? Position(step: position.step - 1) : nil
    }

    /// Seconds until everything in a group has come to rest.
    func duration(of group: Int) -> Double {
        guard groups.indices.contains(group) else { return 0 }
        return max(groups[group].map(\.end).max() ?? 0, releaseDuration(in: group) ?? 0)
    }

    /// Clicks that animate an element; 0 stands for steps that run by themselves.
    func clicks(of element: String) -> [Int] {
        groups.indices.filter { group in groups[group].contains { $0.animation.element == element } }
    }

    /// The group in which a step begins.
    func group(of animationID: String) -> Int? {
        groups.firstIndex { $0.contains { $0.animation.id == animationID } }
    }

    // MARK: - Looks

    /// How a block looks at one moment, relative to how it was designed.
    struct Look: Equatable {
        var isVisible = true
        /// Factor of the block's own opacity.
        var opacity = 1.0
        /// Percent of the slide's width and height.
        var dx = 0.0
        var dy = 0.0
        /// Around the block's center.
        var scale = 1.0
        /// While the block is uncovered: the visible fraction, counted from an edge.
        var reveal: Reveal?
    }

    struct Reveal: Equatable {
        /// "left", "right", "top" or "bottom".
        var edge: String
        var amount: Double
    }

    struct Looks: Equatable {
        fileprivate(set) var layers: [Layer: Look] = [:]
        /// 0 to 1: how much everything behind the blocks is dimmed.
        fileprivate(set) var dimming = 0.0

        subscript(element: String, part: Int?) -> Look { layers[Layer(element: element, part: part)] ?? Look() }

        /// Opacity of the black in front of the slide's picture.
        var shade: Double { (1 - SlideTimeline.dimmedOpacity) * dimming }
    }

    /// The layers a block is drawn in: one, or one for each part.
    func layers(of block: Block) -> [Layer] {
        guard let count = parts[block.id] else { return [Layer(element: block.id)] }
        return (0..<count).map { Layer(element: block.id, part: $0) }
    }

    /// The largest scale a block reaches, so that it can be drawn sharp.
    func largestScale(of element: String) -> Double {
        groups.joined().filter { $0.animation.element == element }.reduce(1) { largest, step in
            switch step.animation.kind {
            case "change": max(largest, step.animation.target?.scale ?? 1)
            default: largest
            }
        }
    }

    /// The looks after everything has happened.
    var finalLooks: Looks { looks(in: groups.count, at: 0) }

    /// `time` is in seconds from the start of the group; infinite is its end.
    func looks(in group: Int, at time: Double) -> Looks {
        var states: [Layer: State] = [:]
        for block in blocks {
            for layer in layers(of: block) { states[layer] = State(isVisible: startsVisible(layer)) }
        }
        var dimming = 0.0
        for index in 0...max(group, 0) {
            let time = index < group ? .infinity : time
            // The dimming ends with the next click.
            if let duration = releaseDuration(in: index) {
                let rest = 1 - Self.progress(time, from: 0, to: duration, curve: "easeInOut").value
                dimming *= rest
                for layer in states.keys { states[layer]?.dimming *= rest }
            }
            guard index < groups.count else { break }
            for step in groups[index] where time >= step.start {
                let progress = Self.progress(time, from: step.start, to: step.end, curve: step.animation.curve)
                if step.animation.kind == "emphasis", step.animation.effect == "dim" {
                    dimming += (1 - dimming) * progress.clamped
                    for (layer, state) in states {
                        let goal = layer.element == step.animation.element ? 0.0 : 1.0
                        states[layer]?.dimming += (goal - state.dimming) * progress.clamped
                    }
                    continue
                }
                for layer in states.keys
                where layer.element == step.animation.element && (step.part == nil || layer.part == step.part) {
                    if var state = states[layer] {
                        state.apply(step.animation, progress, offstage: offstage(step.animation, state))
                        states[layer] = state
                    }
                }
            }
        }
        return Looks(layers: states.mapValues(\.look), dimming: dimming)
    }

    /// A block that appears later is invisible from the start.
    private func startsVisible(_ layer: Layer) -> Bool {
        let first = groups.joined().first {
            $0.animation.element == layer.element && ($0.part == nil || $0.part == layer.part)
                && ["in", "out"].contains($0.animation.kind)
        }
        return first?.animation.kind != "in"
    }

    /// How long the dimming of the group before takes to end in this one; nil if nothing ends here.
    private func releaseDuration(in group: Int) -> Double? {
        func dim(_ step: Step) -> Bool { step.animation.kind == "emphasis" && step.animation.effect == "dim" }
        guard group > 0, let last = groups[group - 1].last(where: dim) else { return nil }
        guard groups.indices.contains(group) else { return 0 }
        return groups[group].contains(where: dim) ? nil : last.end - last.start
    }

    /// The way, in percent, from a block's place to just outside the slide.
    private func offstage(_ animation: SlideAnimation, _ state: State) -> (dx: Double, dy: Double) {
        guard let block = blocks.first(where: { $0.id == animation.element }) else { return (0, 0) }
        let (slideWidth, slideHeight) = (1920.0, 1080.0)
        let angle = (block.rotation ?? 0) * .pi / 180
        let (width, height) = (block.w / 100 * slideWidth, block.h / 100 * slideHeight)
        // Arrow heads and outlines may reach out of the frame.
        let margin = 48.0
        let halfWidth = (abs(width * cos(angle)) + abs(height * sin(angle))) / 2 * state.scale + margin
        let halfHeight = (abs(width * sin(angle)) + abs(height * cos(angle))) / 2 * state.scale + margin
        let x = (block.x + block.w / 2 + state.dx) / 100 * slideWidth
        let y = (block.y + block.h / 2 + state.dy) / 100 * slideHeight
        switch animation.direction {
        case "right": return ((slideWidth - x + halfWidth) / slideWidth * 100, 0)
        case "top": return (0, -(y + halfHeight) / slideHeight * 100)
        case "bottom": return (0, (slideHeight - y + halfHeight) / slideHeight * 100)
        default: return (-(x + halfWidth) / slideWidth * 100, 0)
        }
    }

    // MARK: - Progress

    private struct Progress {
        /// May go beyond 1 with a spring.
        var value: Double
        var isDone: Bool
        var clamped: Double { min(max(value, 0), 1) }
    }

    private static func progress(_ time: Double, from start: Double, to end: Double, curve: String) -> Progress {
        guard time < end else { return Progress(value: 1, isDone: true) }
        guard time > start else { return Progress(value: 0, isDone: false) }
        return Progress(value: eased((time - start) / (end - start), curve), isDone: false)
    }

    /// `t` runs from 0 to 1.
    static func eased(_ t: Double, _ curve: String) -> Double {
        switch curve {
        case "linear": t
        case "easeIn": t * t * t
        case "easeOut": 1 - pow(1 - t, 3)
        case "spring": 1 - exp(-6 * t) * cos(3 * .pi * t) * (1 - t)
        default: t < 0.5 ? 4 * t * t * t : 1 - pow(2 - 2 * t, 3) / 2
        }
    }

    private struct State {
        var isVisible: Bool
        var dx = 0.0
        var dy = 0.0
        var scale = 1.0
        var opacity = 1.0
        var dimming = 0.0
        /// What only lasts while the block appears, disappears or pulses.
        var passing = Look()
        var pulse = 1.0

        mutating func apply(_ step: SlideAnimation, _ progress: Progress, offstage: (dx: Double, dy: Double)) {
            switch step.kind {
            case "in":
                isVisible = true
                passing = progress.isDone ? Look() : Self.passing(step, progress.value, offstage)
            case "out":
                isVisible = !progress.isDone
                passing = progress.isDone ? Look() : Self.passing(step, 1 - progress.value, offstage)
            case "change":
                func moved(_ value: Double, to goal: Double?) -> Double {
                    value + ((goal ?? value) - value) * progress.value
                }
                dx = moved(dx, to: step.target?.dx)
                dy = moved(dy, to: step.target?.dy)
                scale = max(moved(scale, to: step.target?.scale), 0)
                opacity = min(max(moved(opacity, to: step.target?.opacity), 0), 1)
            default:
                pulse = progress.isDone ? 1 : 1 + 0.12 * sin(.pi * progress.clamped)
            }
        }

        /// `presence` runs from 0 (away) to 1 (there).
        private static func passing(
            _ step: SlideAnimation, _ presence: Double, _ offstage: (dx: Double, dy: Double)
        ) -> Look {
            let clamped = min(max(presence, 0), 1)
            switch step.effect {
            case "move": return Look(dx: offstage.dx * (1 - presence), dy: offstage.dy * (1 - presence))
            case "scale": return Look(scale: max(presence, 0))
            case "wipe": return Look(reveal: Reveal(edge: step.direction ?? "left", amount: clamped))
            default: return Look(opacity: clamped)
            }
        }

        var look: Look {
            Look(
                isVisible: isVisible,
                opacity: opacity * passing.opacity * (1 - (1 - SlideTimeline.dimmedOpacity) * dimming),
                dx: dx + passing.dx, dy: dy + passing.dy, scale: scale * passing.scale * pulse, reveal: passing.reveal)
        }
    }
}

nonisolated extension Slide {
    /// Gives copied blocks the animations of their originals, after all others.
    mutating func addAnimations(_ steps: [SlideAnimation], forCopies copies: [String: String]) {
        animations += steps.compactMap { step in
            guard let element = copies[step.element] else { return nil }
            var copy = step
            copy.id = UUID().uuidString
            copy.element = element
            return copy
        }
    }

    /// Removes steps. What ran together with a removed step still starts with a click if that one did.
    mutating func removeAnimations(where isRemoved: (SlideAnimation) -> Bool) {
        var needsClick = false
        animations = animations.compactMap { step in
            let isClick = !["withPrevious", "afterPrevious"].contains(step.trigger)
            if isRemoved(step) {
                needsClick = needsClick || isClick
                return nil
            }
            var step = step
            if needsClick, !isClick { step.trigger = "click" }
            needsClick = false
            return step
        }
    }
}
