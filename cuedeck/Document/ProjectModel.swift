import Foundation

/// A presentation without its pictures. In the file it is split into presentation.json, results.json and one JSON file
/// per slide (see `DeckPackage`); as one object it is the project.json of older files and the online state.
/// Positions and sizes are percentages of the 1920 × 1080 slide.
nonisolated struct ProjectModel: Codable, Equatable {
    /// Version of the file format. Higher ones are kept, so a newer app still recognizes its file.
    static let currentVersion = 2

    var version: Int = Self.currentVersion
    /// Keys the crash-safe results journal (see `ResultsJournal`).
    var projectId: String = UUID().uuidString
    var settings = ProjectSettings()
    var theme: Theme?
    var slides: [Slide] = []
    var timerGroups: [String: TimerGroup] = [:]
    var timers: [String: TimerDef] = [:]
    var sources: [String: SourceSlot] = [:]
    /// Stopped times in seconds; nil means not stopped yet. Only read when opening and written when saving; while
    /// the document is open the current results live in `ResultsStore`, out of reach of undo.
    var results: [String: Double?] = [:]
    /// Incremented on every results change; decides whether the journal is newer than the file.
    var resultsRevision: Int = 0
    var unknown: UnknownFields = [:]
    /// Of results.json. Not part of the single-object form.
    var unknownResultFields: UnknownFields = [:]
}

nonisolated extension ProjectModel {
    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        version = max(fields.take("version") ?? 1, Self.currentVersion)
        projectId = fields.take("projectId") ?? UUID().uuidString
        settings = fields.take("settings") ?? ProjectSettings()
        theme = fields.take("theme")
        slides = fields.takeList("slides") ?? []
        timerGroups = fields.takeDictionary("timerGroups") ?? [:]
        timers = fields.takeDictionary("timers") ?? [:]
        sources = fields.takeDictionary("sources") ?? [:]
        results = fields.take("results") ?? [:]
        resultsRevision = fields.take("resultsRevision") ?? 0
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("version", version)
        try fields.put("projectId", projectId)
        try fields.put("settings", settings, default: ProjectSettings())
        try fields.put("theme", theme)
        try fields.put("slides", slides, default: [])
        try fields.put("timerGroups", timerGroups, default: [:])
        try fields.put("timers", timers, default: [:])
        try fields.put("sources", sources, default: [:])
        try fields.put("results", results, default: [:])
        try fields.put("resultsRevision", resultsRevision, default: 0)
        try fields.finish()
    }

    /// Takes over the journal's results if they are newer than the ones in the file. Returns true if it did.
    @discardableResult
    mutating func adoptResults(from record: ResultsJournal.Record?) -> Bool {
        guard let record, record.revision > resultsRevision else { return false }
        results = record.results
        resultsRevision = record.revision
        return true
    }

    /// A readable id such as "timer3" that is not in `existing`; ids appear in the file and in block references.
    static func uniqueID<Value>(_ prefix: String, in existing: [String: Value]) -> String {
        var number = existing.count + 1
        while existing["\(prefix)\(number)"] != nil { number += 1 }
        return "\(prefix)\(number)"
    }
}

nonisolated struct ProjectSettings: Codable, Equatable {
    var fadeMs: Int = 300
    var presentationScreen: String = "auto"
    var resetResultsKey: KeyList?
    var unknown: UnknownFields = [:]

    init() {}

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        fadeMs = fields.take("fadeMs") ?? 300
        presentationScreen = fields.take("presentationScreen") ?? "auto"
        resetResultsKey = fields.take("resetResultsKey")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("fadeMs", fadeMs, default: 300)
        try fields.put("presentationScreen", presentationScreen, default: "auto")
        try fields.put("resetResultsKey", resetResultsKey)
        try fields.finish()
    }
}

/// Colors and fonts to choose from while designing, by role ("background", "text", "accent"; "heading", "body").
nonisolated struct Theme: Codable, Equatable {
    /// "#RRGGBB" or "#RRGGBBAA".
    var colors: [String: String] = [:]
    /// Font families.
    var fonts: [String: String] = [:]
    var unknown: UnknownFields = [:]

    init(colors: [String: String] = [:], fonts: [String: String] = [:]) {
        self.colors = colors
        self.fonts = fonts
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        colors = fields.takeDictionary("colors") ?? [:]
        fonts = fields.takeDictionary("fonts") ?? [:]
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("colors", colors, default: [:])
        try fields.put("fonts", fonts, default: [:])
        try fields.finish()
    }
}

nonisolated struct TimerGroup: Codable, Equatable {
    var label: String?
    var startKey: KeyList?
    var resetKey: KeyList?
    var unknown: UnknownFields = [:]

    init(label: String? = nil, startKey: KeyList? = nil, resetKey: KeyList? = nil) {
        self.label = label
        self.startKey = startKey
        self.resetKey = resetKey
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        label = fields.take("label")
        startKey = fields.take("startKey")
        resetKey = fields.take("resetKey")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("label", label)
        try fields.put("startKey", startKey)
        try fields.put("resetKey", resetKey)
        try fields.finish()
    }

    var startKeys: [String] {
        get { startKey?.keys ?? [] }
        set { startKey = KeyList.optional(newValue) }
    }

    var resetKeys: [String] {
        get { resetKey?.keys ?? [] }
        set { resetKey = KeyList.optional(newValue) }
    }
}

nonisolated struct TimerDef: Codable, Equatable {
    var label: String = ""
    var group: String = ""
    /// Only "stopwatch" exists; other modes become new values here.
    var mode: String = "stopwatch"
    /// Stops the timer; pressed again on the timer's slide, it resumes.
    var stopKey: KeyList?
    var unknown: UnknownFields = [:]

    init(label: String, group: String, mode: String = "stopwatch", stopKey: KeyList? = nil) {
        self.label = label
        self.group = group
        self.mode = mode
        self.stopKey = stopKey
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        label = fields.take("label") ?? ""
        group = fields.take("group") ?? ""
        mode = fields.take("mode") ?? "stopwatch"
        stopKey = fields.take("stopKey")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("label", label, default: "")
        try fields.put("group", group, default: "")
        try fields.put("mode", mode, default: "stopwatch")
        try fields.put("stopKey", stopKey)
        try fields.finish()
    }

    var stopKeys: [String] {
        get { stopKey?.keys ?? [] }
        set { stopKey = KeyList.optional(newValue) }
    }
}

/// A source slot: the first source is the main source, the others are fallbacks.
nonisolated struct SourceSlot: Codable, Equatable {
    var label: String = ""
    var sources: [SourceRef] = []
    /// Cycles to the slot's next source (main → fallback → main …).
    var switchKey: KeyList?
    var unknown: UnknownFields = [:]

    init(label: String, sources: [SourceRef], switchKey: KeyList? = nil) {
        self.label = label
        self.sources = sources
        self.switchKey = switchKey
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        label = fields.take("label") ?? ""
        sources = fields.takeList("sources") ?? []
        switchKey = fields.take("switchKey")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("label", label, default: "")
        try fields.put("sources", sources, default: [])
        try fields.put("switchKey", switchKey)
        try fields.finish()
    }

    var switchKeys: [String] {
        get { switchKey?.keys ?? [] }
        set { switchKey = KeyList.optional(newValue) }
    }
}

nonisolated struct SourceRef: Codable, Equatable, Hashable {
    /// "usb" or "window".
    var type: String
    /// usb: part of the device name; window: part of the window title or app name (default "AirPlay").
    var match: String?
    /// usb: exact device id; without it the name match or the first free iPhone is used.
    var deviceId: String?
    /// usb: name of the device behind `deviceId`, shown while that phone is unplugged.
    var deviceName: String?
    var unknown: UnknownFields = [:]

    init(type: String, match: String? = nil, deviceId: String? = nil, deviceName: String? = nil) {
        self.type = type
        self.match = match
        self.deviceId = deviceId
        self.deviceName = deviceName
    }

    init(from decoder: Decoder) throws {
        var fields = try FieldReader(decoder)
        guard let type = fields.take("type", as: String.self) else { throw fields.missing("type") }
        self.type = type
        match = fields.take("match")
        deviceId = fields.take("deviceId")
        deviceName = fields.take("deviceName")
        unknown = fields.unknown
    }

    func encode(to encoder: Encoder) throws {
        var fields = FieldWriter(encoder, unknown: unknown)
        try fields.put("type", type)
        try fields.put("match", match)
        try fields.put("deviceId", deviceId)
        try fields.put("deviceName", deviceName)
        try fields.finish()
    }

    /// Equal sources share one key and therefore one capture session (see `SourceHub.feedKey(for:)`).
    var key: String { "\(type)|\(deviceId ?? "")|\(match ?? "")" }
}
