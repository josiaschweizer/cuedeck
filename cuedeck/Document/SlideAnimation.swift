import Foundation

/// One animation step of a slide. Names are strings, so values from a newer app survive.
/// A step whose element does not exist is skipped.
nonisolated struct SlideAnimation: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    /// Id of the block that moves.
    var element: String
    /// To appear or disappear: "fade", "move", "scale" or "wipe". As emphasis: "pulse" or "dim" (dims all others).
    var effect: String = "fade"
    /// "in" (appears), "out" (disappears), "change" (goes to `target`) or "emphasis".
    var kind: String = "in"
    /// "click", "withPrevious" or "afterPrevious".
    var trigger: String = "click"
    /// Where the element comes from or goes to: "left", "right", "top" or "bottom".
    var direction: String?
    var durationMs: Double = 400
    var delayMs: Double = 0
    /// "linear", "easeIn", "easeOut", "easeInOut" or "spring".
    var curve: String = "easeInOut"
    /// Where a "change" ends.
    var target: AnimationTarget?
    /// The parts of the element, e.g. the lines of a text, appear one after the other.
    var byPart = false
    var unknown: UnknownFields = [:]

    init(element: String, kind: String = "in", effect: String = "fade") {
        self.element = element
        self.kind = kind
        self.effect = effect
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        guard let element = fields.take("element", as: String.self) else { throw fields.missing("element") }
        self.element = element
        id = fields.take("id") ?? UUID().uuidString
        effect = fields.take("effect") ?? "fade"
        kind = fields.take("kind") ?? "in"
        trigger = fields.take("trigger") ?? "click"
        direction = fields.take("direction")
        durationMs = fields.take("durationMs") ?? 400
        delayMs = fields.take("delayMs") ?? 0
        curve = fields.take("curve") ?? "easeInOut"
        target = fields.take("to")
        byPart = fields.take("byPart") ?? false
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("id", id)
        try fields.put("element", element)
        try fields.put("effect", effect, default: "fade")
        try fields.put("kind", kind, default: "in")
        try fields.put("trigger", trigger, default: "click")
        try fields.put("direction", direction)
        try fields.put("durationMs", durationMs, default: 400)
        try fields.put("delayMs", delayMs, default: 0)
        try fields.put("curve", curve, default: "easeInOut")
        try fields.put("to", target)
        if byPart { try fields.put("byPart", true) }
        try fields.finish()
    }
}

/// The state after a "change" step, relative to the element as it was designed. Missing values stay as they are.
nonisolated struct AnimationTarget: Codable, Equatable {
    /// Percent of the slide's width and height.
    var dx: Double?
    var dy: Double?
    /// Factor around the element's center.
    var scale: Double?
    /// Factor of the element's own opacity.
    var opacity: Double?
    var unknown: UnknownFields = [:]

    init(dx: Double? = nil, dy: Double? = nil, scale: Double? = nil, opacity: Double? = nil) {
        self.dx = dx
        self.dy = dy
        self.scale = scale
        self.opacity = opacity
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        dx = fields.take("dx")
        dy = fields.take("dy")
        scale = fields.take("scale")
        opacity = fields.take("opacity")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("dx", dx)
        try fields.put("dy", dy)
        try fields.put("scale", scale)
        try fields.put("opacity", opacity)
        try fields.finish()
    }
}

/// How a slide replaces the one before it.
nonisolated struct SlideTransition: Codable, Equatable {
    /// "none", "fade", "push", "cover", "wipe" or "magic" (blocks on both slides move to their new place).
    var effect: String = "fade"
    /// The side the new slide comes from: "left", "right" (default), "top" or "bottom".
    var direction: String?
    /// nil uses the presentation's fade time.
    var durationMs: Double?
    /// As in `SlideAnimation`.
    var curve: String?
    var unknown: UnknownFields = [:]

    init(effect: String = "fade") {
        self.effect = effect
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        effect = fields.take("effect") ?? "fade"
        direction = fields.take("direction")
        durationMs = fields.take("durationMs")
        curve = fields.take("curve")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("effect", effect, default: "fade")
        try fields.put("direction", direction)
        try fields.put("durationMs", durationMs)
        try fields.put("curve", curve)
        try fields.finish()
    }
}
