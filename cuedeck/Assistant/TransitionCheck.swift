/// Finds transitions that are not possible or do something else than intended.
struct TransitionCheck {
    private(set) var problems: [String] = []
    private(set) var hints: [String] = []

    /// `previous` is the slide shown before, nil for the first one.
    init(_ slide: Slide, previous: Slide? = nil) {
        if let transition = slide.transition {
            checkValue(transition.effect, SlideChange.effects, "effect")
            if let direction = transition.direction {
                checkValue(direction, AnimationCheck.directions, "direction")
            }
            if let curve = transition.curve { checkValue(curve, AnimationCheck.curves, "curve") }
            if let duration = transition.durationMs {
                if duration < 0 { problems.append("transition: durationMs cannot be negative.") }
                if duration > 10_000 { hints.append("transition: takes more than 10 seconds.") }
            }
            if transition.effect == "magic", let previous, !Self.sharesBlocks(previous, slide) {
                hints.append(
                    "transition: magic finds no block that is visible on this slide and the one before, so it only "
                        + "fades. Blocks that should move need the same id on both slides.")
            }
        }
        if let advance = slide.advanceAfterMs, advance < 0 {
            problems.append("advanceAfterMs cannot be negative.")
        }
    }

    private static func sharesBlocks(_ earlier: Slide, _ later: Slide) -> Bool {
        let from = SlideScene(id: 0, index: 0, slide: earlier, position: earlier.timeline.end)
        var to = SlideScene(id: 1, index: 1, slide: later)
        to.motion.position = to.motion.timeline.start(at: .infinity)
        return !SceneChange(from: from, to: &to, SlideChange(later.transition, fadeMs: 0)).pairs.isEmpty
    }

    private mutating func checkValue(_ value: String, _ known: [String], _ name: String) {
        if !known.contains(value) {
            problems.append("transition: \(name) cannot be \"\(value)\", only \(known.joined(separator: ", ")).")
        }
    }
}
