import SwiftUI

/// Something the search can find.
struct SearchItem: Identifiable {
    let id: String
    let title: String
    var subtitle = ""
    let systemImage: String
    /// Found too, but after items whose title matches.
    var keywords = ""
    var shortcutText: String?
    /// Kept in the list of recent entries. Slides are not, they belong to one presentation.
    var isRemembered = true
    let run: () -> Void
}

/// Finds commands, slides, timers and devices.
enum CommandSearch {
    private static let recentKey = "recentSearches"
    private static let maxRecent = 6
    private static let maxResults = 40

    /// Everything that can be done now, in the order without a search text.
    static func items(_ actions: EditorActions, commands: [EditorCommand]) -> [SearchItem] {
        let commandItems = commands.filter { $0.isEnabled && $0.id != "edit.search" }.map { command in
            SearchItem(
                id: command.id, title: command.title, subtitle: subtitle(of: command),
                systemImage: command.systemImage, keywords: command.keywords, shortcutText: command.shortcutText,
                run: command.run)
        }
        return commandItems + slides(actions) + timers(actions) + devices(actions)
    }

    /// Every word must be found. Without words, recent entries come first.
    static func find(_ text: String, in items: [SearchItem], recent: [String]) -> [SearchItem] {
        let words = normalized(text).split(separator: " ").map(String.init)
        guard !words.isEmpty else {
            let first = recent.compactMap { id in items.first { $0.id == id } }
            return first + items.filter { !recent.contains($0.id) && !$0.id.hasPrefix("slide:") }
        }
        let scored = items.enumerated().compactMap { position, item in
            score(item, words: words).map { (item, $0 + (recent.contains(item.id) ? 1 : 0), position) }
        }
        // Of equally good ones, the shorter title is closer to what was typed.
        return scored.sorted { ($1.1, $0.0.title.count, $0.2) < ($0.1, $1.0.title.count, $1.2) }.prefix(maxResults).map(
            \.0)
    }

    static var recent: [String] { UserDefaults.standard.stringArray(forKey: recentKey) ?? [] }

    static func remember(_ item: SearchItem) {
        guard item.isRemembered else { return }
        let ids = [item.id] + recent.filter { $0 != item.id }
        UserDefaults.standard.set(Array(ids.prefix(maxRecent)), forKey: recentKey)
    }

    /// nil if a word is missing. The worst word counts, so that one good word does not hide a bad one.
    private static func score(_ item: SearchItem, words: [String]) -> Int? {
        let title = normalized(item.title)
        let more = normalized("\(item.subtitle) \(item.keywords)")
        var result = Int.max
        for word in words {
            let score =
                if title == word { 12 } else if title.hasPrefix(word) { 10 } else if startsWord(word, in: title) {
                    8
                } else if title.contains(word) { 6 } else if startsWord(word, in: more) {
                    4
                } else if more.contains(
                    word)
                { 2 } else { 0 }
            guard score > 0 else { return nil }
            result = min(result, score)
        }
        return result
    }

    private static func startsWord(_ word: String, in text: String) -> Bool {
        text.split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(word) }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func subtitle(of command: EditorCommand) -> String {
        switch command.menu {
        case .insert: "Einfügen"
        case .edit: "Bearbeiten"
        case .arrange: "Anordnen"
        case .slide: "Folie"
        case .animation: "Animation"
        case .presentation: "Präsentation"
        case .view: EditorMode.allCases.contains { command.id == "view.\($0.rawValue)" } ? "Modus" : "Ansicht"
        case .window: "Fenster"
        }
    }

    // MARK: - What the presentation contains

    private static func slides(_ actions: EditorActions) -> [SearchItem] {
        actions.slides.enumerated().map { index, slide in
            let texts = slide.blocks.compactMap { BlockRegistry.definition(for: $0)?.plainText(of: $0) }
            let text = texts.joined(separator: " ").replacingOccurrences(of: "\n", with: " ")
            let notes = slide.notes.replacingOccurrences(of: "\n", with: " ")
            return SearchItem(
                id: "slide:\(slide.id)", title: "Folie \(index + 1)",
                subtitle: text.isEmpty ? notes : text, systemImage: "rectangle", keywords: "\(index + 1) \(notes)",
                isRemembered: false
            ) {
                actions.show(index)
                actions.state.focusSlide()
            }
        }
    }

    private static func timers(_ actions: EditorActions) -> [SearchItem] {
        guard actions.state.canEdit else { return [] }
        return actions.project.timers.keys.sorted().map { id in
            SearchItem(
                id: "timer:\(id)", title: actions.project.timerTitle(id), subtitle: "Timer", systemImage: "stopwatch",
                keywords: "Zeit \(id)", isRemembered: false
            ) { actions.state.sheet = .timers }
        }
    }

    private static func devices(_ actions: EditorActions) -> [SearchItem] {
        guard actions.state.canEdit else { return [] }
        return actions.project.sortedSlotIDs.map { id in
            let phone = actions.project.deviceNumber(ofSlot: id).flatMap { DeviceOrderStore.shared.device(number: $0) }
            return SearchItem(
                id: "device:\(id)", title: actions.project.slotTitle(id), subtitle: phone?.name ?? "kein iPhone",
                systemImage: "iphone", keywords: "iPhone \(actions.project.sources[id]?.label ?? "")",
                isRemembered: false
            ) { actions.state.sheet = .devices }
        }
    }
}
