//
//  ProjectModel.swift
//  cuedeck
//
//  Inhalt von project.json. Positionen und Grössen in Prozent der Folie (1920 × 1080).
//

import Foundation

nonisolated struct ProjectModel: Codable, Equatable {
    var version: Int = 1
    var settings = ProjectSettings()
    var slides: [Slide] = []
    var timerGroups: [String: TimerGroup] = [:]
    var timers: [String: TimerDef] = [:]
    var sources: [String: SourceSlot] = [:]
    /// Gestoppte Zeiten in Sekunden; null = noch nicht gestoppt.
    var results: [String: Double?] = [:]
}

nonisolated extension ProjectModel {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        settings = try c.decodeIfPresent(ProjectSettings.self, forKey: .settings) ?? ProjectSettings()
        slides = try c.decodeIfPresent([Slide].self, forKey: .slides) ?? []
        timerGroups = try c.decodeIfPresent([String: TimerGroup].self, forKey: .timerGroups) ?? [:]
        timers = try c.decodeIfPresent([String: TimerDef].self, forKey: .timers) ?? [:]
        sources = try c.decodeIfPresent([String: SourceSlot].self, forKey: .sources) ?? [:]
        results = try c.decodeIfPresent([String: Double?].self, forKey: .results) ?? [:]
    }
}

nonisolated struct ProjectSettings: Codable, Equatable {
    var fadeMs: Int = 300
    var presentationScreen: String = "auto"
}

nonisolated struct Slide: Codable, Equatable, Identifiable {
    var id: String
    /// Pfad im Archiv, z. B. "slides/02.svg"
    var file: String
    var notes: String = ""
    var hidden: Bool = false
    var blocks: [Block] = []
}

nonisolated extension Slide {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        file = try c.decode(String.self, forKey: .file)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        blocks = try c.decodeIfPresent([Block].self, forKey: .blocks) ?? []
    }
}

/// Ein Baustein auf einer Folie. `type` bestimmt, welche Felder genutzt werden:
/// "screen" (source, fill, radius), "timer" (timer, style), "timerResult" (timer, placeholder, style).
nonisolated struct Block: Codable, Equatable, Identifiable {
    var id: String
    var type: String
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    var source: String?
    var fill: String?
    var radius: Double?
    var timer: String?
    var placeholder: String?
    var style: TextStyle?
}

nonisolated struct TextStyle: Codable, Equatable {
    var font: String?
    var size: Double?
    var color: String?
    var align: String?
}

nonisolated struct TimerGroup: Codable, Equatable {
    var startKey: String?
    var resetKey: String?
}

nonisolated struct TimerDef: Codable, Equatable {
    var label: String
    var group: String
    var mode: String
    var stopKey: String?
}

/// Ein Quellen-Slot: erste Quelle ist die Hauptquelle, die weiteren sind Ersatz.
nonisolated struct SourceSlot: Codable, Equatable {
    var label: String
    var sources: [SourceRef]
}

nonisolated struct SourceRef: Codable, Equatable {
    /// "usb" oder "window"
    var type: String
    var match: String?
    var deviceId: String?
}
