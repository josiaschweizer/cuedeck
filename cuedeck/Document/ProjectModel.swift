import Foundation

/// Contents of project.json. Positions and sizes are percentages of the 1920 × 1080 slide.
nonisolated struct ProjectModel: Codable, Equatable {
    var version: Int = 1
    /// Keys the crash-safe results journal (see `ResultsJournal`).
    var projectId: String = UUID().uuidString
    var settings = ProjectSettings()
    var slides: [Slide] = []
    var timerGroups: [String: TimerGroup] = [:]
    var timers: [String: TimerDef] = [:]
    var sources: [String: SourceSlot] = [:]
    /// Stopped times in seconds; nil means not stopped yet.
    var results: [String: Double?] = [:]
    /// Incremented on every results change; decides whether the journal is newer than the file.
    var resultsRevision: Int = 0
}

nonisolated extension ProjectModel {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        projectId = (try? container.decodeIfPresent(String.self, forKey: .projectId)) ?? UUID().uuidString
        settings = (try? container.decodeIfPresent(ProjectSettings.self, forKey: .settings)) ?? ProjectSettings()
        slides = try container.decodeIfPresent([Slide].self, forKey: .slides) ?? []
        timerGroups = (try? container.decodeIfPresent([String: TimerGroup].self, forKey: .timerGroups)) ?? [:]
        timers = (try? container.decodeIfPresent([String: TimerDef].self, forKey: .timers)) ?? [:]
        sources = (try? container.decodeIfPresent([String: SourceSlot].self, forKey: .sources)) ?? [:]
        results = (try? container.decodeIfPresent([String: Double?].self, forKey: .results)) ?? [:]
        resultsRevision = (try? container.decodeIfPresent(Int.self, forKey: .resultsRevision)) ?? 0
    }

    var clearedResults: [String: Double?] {
        Dictionary(uniqueKeysWithValues: timers.keys.map { ($0, Double?.none) })
    }
}

nonisolated struct ProjectSettings: Codable, Equatable {
    var fadeMs: Int = 300
    var presentationScreen: String = "auto"
    var resetResultsKey: String?

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fadeMs = (try? container.decodeIfPresent(Int.self, forKey: .fadeMs)) ?? 300
        presentationScreen = (try? container.decodeIfPresent(String.self, forKey: .presentationScreen)) ?? "auto"
        resetResultsKey = try? container.decodeIfPresent(String.self, forKey: .resetResultsKey)
    }
}

nonisolated struct Slide: Codable, Equatable, Identifiable {
    var id: String
    /// Path inside the archive, e.g. "slides/02.svg".
    var file: String
    var notes: String = ""
    var hidden: Bool = false
    var blocks: [Block] = []
}

nonisolated extension Slide {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        file = try container.decode(String.self, forKey: .file)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        hidden = try container.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        // One malformed block must not make the whole file unreadable.
        blocks = (try? container.decodeIfPresent([LossyBlock].self, forKey: .blocks))?.compactMap(\.block) ?? []
    }
}

nonisolated private struct LossyBlock: Decodable {
    let block: Block?
    init(from decoder: Decoder) throws { block = try? Block(from: decoder) }
}

/// A block on a slide. `type` decides which fields are used:
/// "screen" (source, fill, radius), "timer" (timer, style), "timerResult" (timer, placeholder, style).
nonisolated struct Block: Codable, Equatable, Identifiable {
    var id: String
    var type: String
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    /// Source slot id (screen block).
    var source: String?
    /// "fill" crops to the frame, "fit" shows the whole image.
    var fill: String?
    /// Corner radius in pixels of the 1920-wide slide.
    var radius: Double?
    var timer: String?
    var placeholder: String?
    var style: TextStyle?
    /// Screen block: draws a Dynamic Island capsule on top of the live picture.
    var island: Bool?

    init(id: String = UUID().uuidString, type: String, x: Double, y: Double, w: Double, h: Double) {
        self.id = id
        self.type = type
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        type = try container.decode(String.self, forKey: .type)
        x = (try? container.decodeIfPresent(Double.self, forKey: .x)) ?? 0
        y = (try? container.decodeIfPresent(Double.self, forKey: .y)) ?? 0
        w = (try? container.decodeIfPresent(Double.self, forKey: .w)) ?? 20
        h = (try? container.decodeIfPresent(Double.self, forKey: .h)) ?? 10
        source = try? container.decodeIfPresent(String.self, forKey: .source)
        fill = try? container.decodeIfPresent(String.self, forKey: .fill)
        radius = try? container.decodeIfPresent(Double.self, forKey: .radius)
        timer = try? container.decodeIfPresent(String.self, forKey: .timer)
        placeholder = try? container.decodeIfPresent(String.self, forKey: .placeholder)
        style = try? container.decodeIfPresent(TextStyle.self, forKey: .style)
        island = try? container.decodeIfPresent(Bool.self, forKey: .island)
    }
}

nonisolated struct TextStyle: Codable, Equatable {
    /// Font family, e.g. "Geist Mono"; falls back to the system font if not installed.
    var font: String?
    /// "regular", "medium", "semibold" or "bold".
    var weight: String?
    /// Percent of the font size, as in Figma (e.g. -2).
    var letterSpacing: Double?
    /// Font size in pixels of the 1920-wide slide; without it the text follows the block height.
    var size: Double?
    var color: String?
    /// "left", "center" or "right".
    var align: String?
}

nonisolated struct TimerGroup: Codable, Equatable {
    var label: String?
    var startKey: String?
    var resetKey: String?
}

nonisolated struct TimerDef: Codable, Equatable {
    var label: String = ""
    var group: String = ""
    /// Only "stopwatch" exists; other modes become new values here.
    var mode: String = "stopwatch"
    var stopKey: String?

    init(label: String, group: String, mode: String = "stopwatch", stopKey: String? = nil) {
        self.label = label
        self.group = group
        self.mode = mode
        self.stopKey = stopKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        label = (try? container.decodeIfPresent(String.self, forKey: .label)) ?? ""
        group = (try? container.decodeIfPresent(String.self, forKey: .group)) ?? ""
        mode = (try? container.decodeIfPresent(String.self, forKey: .mode)) ?? "stopwatch"
        stopKey = try? container.decodeIfPresent(String.self, forKey: .stopKey)
    }
}

/// A source slot: the first source is the main source, the others are fallbacks.
nonisolated struct SourceSlot: Codable, Equatable {
    var label: String = ""
    var sources: [SourceRef] = []
    /// Cycles to the slot's next source (main → fallback → main …).
    var switchKey: String?

    init(label: String, sources: [SourceRef], switchKey: String? = nil) {
        self.label = label
        self.sources = sources
        self.switchKey = switchKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        label = (try? container.decodeIfPresent(String.self, forKey: .label)) ?? ""
        sources = (try? container.decodeIfPresent([SourceRef].self, forKey: .sources)) ?? []
        switchKey = try? container.decodeIfPresent(String.self, forKey: .switchKey)
    }
}

nonisolated struct SourceRef: Codable, Equatable, Hashable {
    /// "usb" or "window".
    var type: String
    /// usb: part of the device name; window: part of the window title or app name (default "AirPlay").
    var match: String?
    /// usb: exact device id; without it the name match or the first free iPhone is used.
    var deviceId: String?

    /// Equal sources share one key and therefore one capture session (see `SourceHub.feedKey(for:)`).
    var key: String { "\(type)|\(deviceId ?? "")|\(match ?? "")" }
}
