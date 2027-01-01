import Foundation

/// One animation step of a slide. Names are strings, so values from a newer app survive.
/// A step whose element does not exist is skipped.
nonisolated struct SlideAnimation: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    /// Id of the block that moves.
    var element: String
    /// "fade", "move", "scale" or "wipe".
    var effect: String = "fade"
    /// "in" (appears), "out" (disappears) or "emphasis" (stays).
    var kind: String = "in"
    /// "click", "withPrevious" or "afterPrevious".
    var trigger: String = "click"
    /// Where the element comes from or goes to: "left", "right", "top" or "bottom".
    var direction: String?
    var durationMs: Double = 400
    var delayMs: Double = 0
    /// "linear", "easeIn", "easeOut" or "easeInOut".
    var curve: String = "easeInOut"
    var unknown: UnknownFields = [:]

    init(element: String) {
        self.element = element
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
        try fields.finish()
    }
}

/// How a slide replaces the one before it.
nonisolated struct SlideTransition: Codable, Equatable {
    /// "none", "fade", "push" or "wipe".
    var effect: String = "fade"
    /// The side the new slide comes from: "left", "right", "top" or "bottom".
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
