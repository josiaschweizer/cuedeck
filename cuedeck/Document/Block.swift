import Foundation

/// An element on a slide. These fields are the same for every type; everything else is in `properties`, and only the
/// type's `BlockDefinition` knows what it means.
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
    var properties: PropertyValues = [:]
    var unknown: UnknownFields = [:]

    private static let sharedFields = ["id", "type", "x", "y", "w", "h", "rotation", "opacity"]

    init(id: String = UUID().uuidString, type: String, x: Double = 0, y: Double = 0, w: Double = 0, h: Double = 0) {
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
        if let properties = fields.take("properties", as: PropertyValues.self) {
            self.properties = properties
            unknown = fields.unknown
        } else {
            // The older flat form, with the properties next to the shared fields.
            properties = fields.unknown.filter { !Self.sharedFields.contains($0.key) }
            unknown = fields.unknown.filter { Self.sharedFields.contains($0.key) }
        }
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
        try fields.put("properties", properties)
        try fields.finish()
    }

    /// A block's JSON in the older flat form, which every app version can read. Stays as it is where the flat form would
    /// be ambiguous. Same rule as `flatBlock` in the web version.
    static func flat(_ block: JSONValue) -> JSONValue {
        guard var fields = block.objectValue, let properties = fields.removeValue(forKey: "properties")?.objectValue,
            fields.keys.allSatisfy(sharedFields.contains),
            !properties.keys.contains(where: { sharedFields.contains($0) || $0 == "properties" })
        else { return block }
        return .object(fields.merging(properties) { $1 })
    }

    /// The properties as the type's own structure, e.g. `block[TimerProperties.self].timer`.
    subscript<Group: PropertyGroup>(_ type: Group.Type) -> Group {
        get { Group(values: properties) }
        set { properties = newValue.values }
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
