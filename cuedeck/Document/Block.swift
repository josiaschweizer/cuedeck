import Foundation

/// An element on a slide. `type` decides which fields are used:
///
/// - live: "screen" (source, fill, radius, island, background), "timer" (timer, style), "timerResult" (timer,
///   placeholder, style)
/// - designed: "text" (text, style), "shape" (shape, color, stroke, radius), "line" (stroke, flipped, startCap, endCap),
///   "image" (media, fill, radius)
///
/// The designed types are only stored so far, nothing draws them yet.
nonisolated struct Block: Codable, Equatable, Identifiable {
    /// Stays the same for the life of the block, because animation steps refer to it.
    var id: String
    var type: String
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    /// Clockwise in degrees around the center.
    var rotation: Double?
    /// 0 to 1; nil is 1.
    var opacity: Double?
    /// Source slot id (screen block).
    var source: String?
    /// How a picture fits its frame, not a color: "fill" crops to the frame, "fit" shows the whole image.
    var fill: String?
    /// Corner radius in pixels of the 1920-wide slide.
    var radius: Double?
    var timer: String?
    var placeholder: String?
    var style: TextStyle?
    /// Screen block: draws a Dynamic Island capsule on top of the live picture.
    var island: Bool?
    /// Screen block: "#RRGGBB" behind the picture, visible without a signal and around a "fit" picture.
    var background: String?
    /// Text block: bold and italic as Markdown, as in the notes.
    var text: String?
    /// Shape block: "rectangle" or "ellipse".
    var shape: String?
    /// Shape block: "#RRGGBB" or "#RRGGBBAA" inside the shape; nil is empty.
    var color: String?
    var stroke: Stroke?
    /// Line block: false goes from the frame's top left to its bottom right, true from bottom left to top right.
    var flipped: Bool?
    /// Line block: "none" or "arrow".
    var startCap: String?
    var endCap: String?
    /// Image block: path inside the file, e.g. "media/<hash>.png".
    var media: String?
    var unknown: UnknownFields = [:]

    init(id: String = UUID().uuidString, type: String, x: Double, y: Double, w: Double, h: Double) {
        self.id = id
        self.type = type
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        guard let type = fields.take("type", as: String.self) else { throw fields.missing("type") }
        self.type = type
        let id = fields.take("id", as: String.self) ?? ""
        self.id = id.isEmpty ? UUID().uuidString : id
        x = fields.take("x") ?? 0
        y = fields.take("y") ?? 0
        w = fields.take("w") ?? 20
        h = fields.take("h") ?? 10
        rotation = fields.take("rotation")
        opacity = fields.take("opacity")
        source = fields.take("source")
        fill = fields.take("fill")
        radius = fields.take("radius")
        timer = fields.take("timer")
        placeholder = fields.take("placeholder")
        style = fields.take("style")
        island = fields.take("island")
        background = fields.take("background")
        text = fields.take("text")
        shape = fields.take("shape")
        color = fields.take("color")
        stroke = fields.take("stroke")
        flipped = fields.take("flipped")
        startCap = fields.take("startCap")
        endCap = fields.take("endCap")
        media = fields.take("media")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("id", id)
        try fields.put("type", type)
        try fields.put("x", x, default: 0)
        try fields.put("y", y, default: 0)
        try fields.put("w", w, default: 20)
        try fields.put("h", h, default: 10)
        try fields.put("rotation", rotation)
        try fields.put("opacity", opacity)
        try fields.put("source", source)
        try fields.put("fill", fill)
        try fields.put("radius", radius)
        try fields.put("timer", timer)
        try fields.put("placeholder", placeholder)
        try fields.put("style", style)
        try fields.put("island", island)
        try fields.put("background", background)
        try fields.put("text", text)
        try fields.put("shape", shape)
        try fields.put("color", color)
        try fields.put("stroke", stroke)
        try fields.put("flipped", flipped)
        try fields.put("startCap", startCap)
        try fields.put("endCap", endCap)
        try fields.put("media", media)
        try fields.finish()
    }

    var frame: BlockFrame {
        get { BlockFrame(x: x, y: y, w: w, h: h) }
        set {
            x = newValue.x
            y = newValue.y
            w = newValue.w
            h = newValue.h
        }
    }
}

/// Outline of a shape, or the line itself.
nonisolated struct Stroke: Codable, Equatable {
    /// "#RRGGBB" or "#RRGGBBAA".
    var color: String?
    /// Pixels of the 1920-wide slide.
    var width: Double?
    /// Lengths of dashes and gaps in slide pixels; nil is solid.
    var dash: [Double]?
    var unknown: UnknownFields = [:]

    init(color: String? = nil, width: Double? = nil, dash: [Double]? = nil) {
        self.color = color
        self.width = width
        self.dash = dash
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        color = fields.take("color")
        width = fields.take("width")
        dash = fields.take("dash")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("color", color)
        try fields.put("width", width)
        try fields.put("dash", dash)
        try fields.finish()
    }
}

nonisolated struct TextStyle: Codable, Equatable {
    /// Font family, e.g. "Geist Mono"; falls back to the system font if not installed.
    var font: String?
    /// One of `BlockFont.weights`, e.g. "light", "regular", "medium".
    var weight: String?
    /// Percent of the font size, as in Figma (e.g. -2).
    var letterSpacing: Double?
    /// Font size in pixels of the 1920-wide slide; without it the text follows the block height.
    var size: Double?
    var color: String?
    /// "left", "center" or "right".
    var align: String?
    /// Text block: "top", "middle" or "bottom".
    var verticalAlign: String?
    /// Text block: percent of the font size, as in Figma (e.g. 120).
    var lineHeight: Double?
    var unknown: UnknownFields = [:]

    init(
        font: String? = nil, weight: String? = nil, letterSpacing: Double? = nil, size: Double? = nil,
        color: String? = nil, align: String? = nil
    ) {
        self.font = font
        self.weight = weight
        self.letterSpacing = letterSpacing
        self.size = size
        self.color = color
        self.align = align
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        font = fields.take("font")
        weight = fields.take("weight")
        letterSpacing = fields.take("letterSpacing")
        size = fields.take("size")
        color = fields.take("color")
        align = fields.take("align")
        verticalAlign = fields.take("verticalAlign")
        lineHeight = fields.take("lineHeight")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("font", font)
        try fields.put("weight", weight)
        try fields.put("letterSpacing", letterSpacing)
        try fields.put("size", size)
        try fields.put("color", color)
        try fields.put("align", align)
        try fields.put("verticalAlign", verticalAlign)
        try fields.put("lineHeight", lineHeight)
        try fields.finish()
    }
}
