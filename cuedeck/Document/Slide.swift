import Foundation

/// One slide, `slides/<id>.json` in the file. A slide needs no picture; then it shows its background.
nonisolated struct Slide: Codable, Equatable, Identifiable {
    var id: String
    /// Full-slide picture inside the file, e.g. "media/<hash>.png".
    var picture: String?
    var background: SlideBackground?
    var notes: String = ""
    var hidden: Bool = false
    /// All elements on the slide, the last one in front.
    var blocks: [Block] = []
    /// Steps in the order they run.
    var animations: [SlideAnimation] = []
    /// How this slide appears; nil uses the presentation's cross-fade.
    var transition: SlideTransition?
    /// Goes on to the next slide by itself this long after the last step; nil waits for a click.
    var advanceAfterMs: Double?
    /// Node id of the slide in Figma, so a new export finds its slide again after slides were added or moved.
    var figmaId: String?
    var unknown: UnknownFields = [:]
    /// Content of a slide file that could not be read, empty if the file was missing. The slide then stands in for it,
    /// and the content is kept (see `DeckPackage`). Never part of the slide's own JSON.
    var damagedContent: Data?

    init(id: String, picture: String? = nil) {
        self.id = id
        self.picture = picture
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        id = fields.take("id") ?? ""
        // Older files and the online state call the picture "file".
        let file = fields.take("file", as: String.self)
        let path = fields.take("picture") ?? file
        picture = path?.isEmpty == true ? nil : path
        background = fields.take("background")
        notes = fields.take("notes") ?? ""
        hidden = fields.take("hidden") ?? false
        blocks = fields.takeList("blocks") ?? []
        animations = fields.takeList("animations") ?? []
        transition = fields.take("transition")
        advanceAfterMs = fields.take("advanceAfterMs")
        figmaId = fields.take("figmaId")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("id", id)
        try fields.put("picture", picture)
        try fields.put("background", background)
        try fields.put("notes", notes, default: "")
        try fields.put("hidden", hidden, default: false)
        try fields.put("blocks", blocks, default: [])
        try fields.put("animations", animations.isEmpty ? nil : animations)
        try fields.put("transition", transition)
        try fields.put("advanceAfterMs", advanceAfterMs)
        try fields.put("figmaId", figmaId)
        try fields.finish()
    }

    /// A damaged slide that nobody has worked on since; its file must stay as it is.
    var isUntouchedDamage: Bool {
        guard damagedContent != nil else { return false }
        var empty = Slide(id: id)
        empty.damagedContent = damagedContent
        return self == empty
    }
}

/// What a slide without a picture shows. An object, so that gradients or pictures can follow.
nonisolated struct SlideBackground: Codable, Equatable {
    /// "#RRGGBB"; nil is black.
    var color: String?
    var unknown: UnknownFields = [:]

    init(color: String? = nil) {
        self.color = color
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        color = fields.take("color")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("color", color)
        try fields.finish()
    }
}
