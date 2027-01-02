/// Finds animation steps that do nothing or something else than intended.
struct AnimationCheck {
    private(set) var problems: [String] = []
    private(set) var hints: [String] = []

    /// Values by field, as `SlideTimeline` knows them. Also the source of the descriptions for AI apps.
    static let kinds = ["in", "out", "change", "emphasis"]
    static let appearing = ["fade", "move", "scale", "wipe"]
    static let emphasizing = ["pulse", "dim"]
    static let triggers = SlideAnimation.triggers.map(\.value)
    static let directions = SlideAnimation.directions.map(\.value)
    static let curves = SlideAnimation.curves.map(\.value)

    init(_ slide: Slide) {
        if Set(slide.animations.map(\.id)).count < slide.animations.count {
            problems.append("several animations have the same id.")
        }
        /// Whether a block is visible, as far as the steps so far have shown or hidden it.
        var isVisible: [String: Bool] = [:]
        for (index, step) in slide.animations.enumerated() {
            let name = "animation \(index + 1) (\(step.id))"
            guard let block = slide.blocks.first(where: { $0.id == step.element }) else {
                problems.append("\(name): there is no block with the id \"\(step.element)\".")
                continue
            }
            checkValue(step.kind, Self.kinds, "\(name): kind")
            checkValue(step.trigger, Self.triggers, "\(name): trigger")
            checkValue(step.curve, Self.curves, "\(name): curve")
            if let direction = step.direction { checkValue(direction, Self.directions, "\(name): direction") }
            if step.durationMs < 0 || step.delayMs < 0 { problems.append("\(name): times cannot be negative.") }
            if step.durationMs + step.delayMs > 10_000 { hints.append("\(name): takes more than 10 seconds.") }
            switch step.kind {
            case "in":
                checkValue(step.effect, Self.appearing, "\(name): effect")
                if isVisible[block.id] == true { hints.append("\(name): the block is visible already.") }
                isVisible[block.id] = true
                if step.byPart, BlockRegistry.partCount(of: block) < 2 {
                    hints.append("\(name): the block has only one part, so byPart does nothing.")
                }
            case "out":
                checkValue(step.effect, Self.appearing, "\(name): effect")
                if isVisible[block.id] == false { hints.append("\(name): the block is gone already.") }
                isVisible[block.id] = false
            case "change":
                let target = step.target
                if target?.dx == nil, target?.dy == nil, target?.scale == nil, target?.opacity == nil {
                    problems.append("\(name): a change needs \"to\" with dx, dy, scale or opacity.")
                }
                if let scale = target?.scale, scale < 0 { problems.append("\(name): scale cannot be negative.") }
                if let opacity = target?.opacity, !(0...1).contains(opacity) {
                    problems.append("\(name): opacity goes from 0 to 1.")
                }
            case "emphasis": checkValue(step.effect, Self.emphasizing, "\(name): effect")
            default: break
            }
        }
    }

    private mutating func checkValue(_ value: String, _ known: [String], _ name: String) {
        if !known.contains(value) {
            problems.append("\(name) cannot be \"\(value)\", only \(known.joined(separator: ", ")).")
        }
    }
}
