import AppKit
import Supabase
import SwiftUI

/// Runs the tools described in `tools.json` on the open presentations. Every change goes through the document of its
/// window, so it is visible at once, can be undone and is saved and synced like a change by hand.
struct AssistantTools {
    let client: String

    static func run(_ request: AssistantRequest) async -> AssistantReply {
        let tools = AssistantTools(client: request.client)
        do {
            return try await tools.call(request.tool, request.arguments)
        } catch let error as DecodingError {
            return .failure("Wrong arguments: \(error.summary)")
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func call(_ tool: String, _ arguments: AnyJSON) async throws -> AssistantReply {
        switch tool {
        case "get_guide": .text(String(decoding: AssistantResources.data("guide.txt"), as: UTF8.self))
        case "list_presentations": try listPresentations()
        case "open_presentation": try await openPresentation(arguments.decoded(as: OpenArguments.self))
        case "create_presentation": try await createPresentation(arguments.decoded(as: CreateArguments.self))
        case "get_presentation": try getPresentation(arguments.decoded(as: GetArguments.self))
        case "import_slides": try await importSlides(arguments.decoded(as: ImportArguments.self))
        case "apply_figma": try await applyFigma(arguments.decoded(as: FigmaArguments.self))
        case "update_slides": try await updateSlides(arguments.decoded(as: UpdateArguments.self))
        case "arrange_slides": try await arrangeSlides(arguments.decoded(as: ArrangeArguments.self))
        case "update_settings": try await updateSettings(arguments.decoded(as: SettingsArguments.self))
        case "render_slides": try await renderSlides(arguments.decoded(as: RenderArguments.self))
        case "check_presentation": try checkPresentation(arguments.decoded(as: DeckArguments.self))
        case "list_backups": try listBackups(arguments.decoded(as: DeckArguments.self))
        case "restore_backup": try await restoreBackup(arguments.decoded(as: RestoreArguments.self))
        default: .failure("Unknown tool \"\(tool)\".")
        }
    }

    // MARK: - Presentations

    struct DeckArguments: Decodable { var presentation: String? }

    struct OpenArguments: Decodable { var id: String }

    struct CreateArguments: Decodable {
        var name: String
        var folder: String
    }

    private func listPresentations() throws -> AssistantReply {
        struct Listing: Encodable {
            struct Open: Encodable {
                var presentation: String
                var title: String
                var file: String?
                var slides: Int
                var isOnline: Bool
                var isEditable: Bool
                var isPresenting: Bool
            }
            struct Recent: Encodable {
                var id: String
                var title: String
                var isOnline: Bool
                var changed: Date
            }
            var open: [Open]
            var recent: [Recent]
        }
        let open = OpenDecks.shared.decks.map { deck in
            Listing.Open(
                presentation: deck.shortID, title: deck.title, file: deck.fileURL?.path,
                slides: deck.document.wrappedValue.project.slides.count,
                isOnline: OnlineFiles.deckID(of: deck.fileURL) != nil, isEditable: deck.canEdit(),
                isPresenting: deck.isPresenting())
        }
        let recent = Self.recentDecks.sorted { $0.date > $1.date }
            .map { Listing.Recent(id: Self.id(of: $0), title: $0.name, isOnline: $0.isOnline, changed: $0.date) }
        return try json(Listing(open: open, recent: recent))
    }

    private static var recentDecks: [RecentDeck] { RecentDeck.localFiles() + RecentDeck.onlineCopies() }

    private static func id(of deck: RecentDeck) -> String {
        switch deck.place {
        case .local(let url): url.path
        case .online(let deckID, _): deckID.uuidString.lowercased()
        }
    }

    private func openPresentation(_ arguments: OpenArguments) async throws -> AssistantReply {
        if let recent = Self.recentDecks.first(where: { Self.id(of: $0) == arguments.id }) {
            let model = StartModel()
            guard let file = await model.file(of: recent) else { throw AssistantError(model.message) }
            return try await open(file)
        }
        let file = try await FolderAccess.shared.url(at: arguments.id, client: client)
        guard file.pathExtension == "cuedeck" else { throw AssistantError("Not a .cuedeck file: \(file.path)") }
        return try await open(file)
    }

    private func createPresentation(_ arguments: CreateArguments) async throws -> AssistantReply {
        let name = arguments.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains(where: { "/:".contains($0) }) else {
            throw AssistantError("\"\(arguments.name)\" cannot be used as a file name.")
        }
        let folder = try await FolderAccess.shared.url(at: arguments.folder, client: client)
        let file = folder.appending(path: "\(name).cuedeck")
        try CuedeckDocument().archive().write(to: file, options: .withoutOverwriting)
        return try await open(file)
    }

    private func open(_ file: URL) async throws -> AssistantReply {
        _ = try await NSDocumentController.shared.openDocument(withContentsOf: file, display: true)
        // The window registers itself a moment later.
        for _ in 0..<50 {
            if let deck = OpenDecks.shared.decks.first(where: { $0.fileURL?.path == file.path }) {
                return .text("Open. presentation: \(deck.shortID), title: \(deck.title)")
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw AssistantError("The presentation did not open.")
    }

    // MARK: - Reading

    struct GetArguments: Decodable {
        var presentation: String?
        var slides: [Int]?
        var notes: Bool?
    }

    private func getPresentation(_ arguments: GetArguments) throws -> AssistantReply {
        struct Content: Encodable {
            struct SlideInfo: Encodable {
                var number: Int
                var id: String
                var figmaId: String?
                var picture: String?
                var background: SlideBackground?
                var hidden: Bool
                var notes: String?
                var blocks: [Block]
                var animations: [SlideAnimation]?
                var transition: SlideTransition?
            }
            var presentation: String
            var title: String
            var slideCount: Int
            var slides: [SlideInfo]
            var timerGroups: [String: TimerGroup]
            var timers: [String: TimerDef]
            var devices: [String: SourceSlot]
            var fadeMs: Int
            var resetResultsKey: KeyList?
        }
        let deck = try deck(arguments.presentation)
        let project = deck.document.wrappedValue.project
        let indices = try arguments.slides.map { try Self.indices($0, in: project) } ?? Array(project.slides.indices)
        let slides = indices.map { index in
            let slide = project.slides[index]
            return Content.SlideInfo(
                number: index + 1, id: slide.id, figmaId: slide.figmaId, picture: slide.picture,
                background: slide.background, hidden: slide.hidden,
                notes: arguments.notes == false ? nil : slide.notes, blocks: slide.blocks,
                animations: slide.animations.isEmpty ? nil : slide.animations, transition: slide.transition)
        }
        return try json(
            Content(
                presentation: deck.shortID, title: deck.title, slideCount: project.slides.count, slides: slides,
                timerGroups: project.timerGroups, timers: project.timers, devices: project.sources,
                fadeMs: project.settings.fadeMs, resetResultsKey: project.settings.resetResultsKey))
    }

    struct RenderArguments: Decodable {
        var presentation: String?
        var slides: [Int]
        var width: Int?
    }

    private func renderSlides(_ arguments: RenderArguments) async throws -> AssistantReply {
        let document = try deck(arguments.presentation).document.wrappedValue
        // AI apps reject answers above about 1 MB.
        guard (1...6).contains(arguments.slides.count) else { throw AssistantError("Ask for 1 to 6 slides at a time.") }
        let indices = try Self.indices(arguments.slides, in: document.project)
        let width = min(max(arguments.width ?? 960, 320), indices.count == 1 ? 1920 : 960)
        let pictures = await DeckRenderer.jpegs(of: indices, in: document, width: width)
        return AssistantReply(
            content: indices.flatMap { index -> [AssistantReply.Content] in
                guard let picture = pictures[index] else { return [.text("Slide \(index + 1): cannot be drawn")] }
                return [.text("Slide \(index + 1)"), .jpeg(picture)]
            })
    }

    private func checkPresentation(_ arguments: DeckArguments) throws -> AssistantReply {
        try json(DeckCheck(deck(arguments.presentation).document.wrappedValue))
    }

    // MARK: - Slides

    struct ImportArguments: Decodable {
        enum Mode: String, Decodable { case update, append }

        var presentation: String?
        var path: String
        var mode: Mode?
        var figmaIds: [String]?
        var removeMissing: Bool?
    }

    private func importSlides(_ arguments: ImportArguments) async throws -> AssistantReply {
        let deck = try editableDeck(arguments.presentation)
        let url = try await FolderAccess.shared.url(at: arguments.path, client: client)
        let files = await Task.detached { SlideFile.read([url]) }.value
        guard !files.isEmpty else { throw AssistantError("No PNG or SVG files in \(url.path).") }
        let update = SlideUpdate(files: files)
        let report = try await edit(deck, "\(files.count) Folien importiert", alwaysBackUp: true) { document in
            if arguments.mode == .append {
                for file in files { document.append(file) }
                return ["Added \(files.count) slides at the end."]
            }
            if let figmaIDs = arguments.figmaIds {
                return try update.apply(
                    to: &document, figmaIDs: figmaIDs, removeMissing: arguments.removeMissing ?? false)
            }
            return try update.apply(to: &document)
        }
        return .text(report.joined(separator: "\n"))
    }

    struct FigmaArguments: Decodable {
        var presentation: String?
        var slides: [FigmaSlide]
    }

    private func applyFigma(_ arguments: FigmaArguments) async throws -> AssistantReply {
        let deck = try editableDeck(arguments.presentation)
        let result = try await edit(deck, "Notizen und Bausteine aus Figma übernommen") { document in
            var figma = FigmaImport()
            try figma.apply(arguments.slides, to: &document.project)
            return figma
        }
        let summary = "Updated \(arguments.slides.count) slides with \(result.blockCount) blocks from Figma."
        return .text(([summary] + result.warnings).joined(separator: "\n"))
    }

    /// A slide by its number or its id.
    enum SlideReference: Decodable {
        case number(Int)
        case id(String)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(Int.self) {
                self = .number(number)
            } else {
                self = .id(try container.decode(String.self))
            }
        }

        func index(in project: ProjectModel) throws -> Int {
            switch self {
            case .number(let number): return try AssistantTools.indices([number], in: project)[0]
            case .id(let id):
                guard let index = project.slides.firstIndex(where: { $0.id == id }) else {
                    throw AssistantError("There is no slide with the id \"\(id)\".")
                }
                return index
            }
        }
    }

    struct UpdateArguments: Decodable {
        struct Change: Decodable {
            var slide: SlideReference
            var notes: String?
            var hidden: Bool?
            var blocks: [Block]?
        }
        var presentation: String?
        var slides: [Change]
    }

    private func updateSlides(_ arguments: UpdateArguments) async throws -> AssistantReply {
        let deck = try editableDeck(arguments.presentation)
        try await edit(deck, "\(arguments.slides.count) Folien bearbeitet") { document in
            for change in arguments.slides {
                let index = try change.slide.index(in: document.project)
                if let notes = change.notes { document.project.slides[index].notes = notes }
                if let hidden = change.hidden { document.project.slides[index].hidden = hidden }
                if let blocks = change.blocks { document.project.slides[index].blocks = blocks }
            }
        }
        return .text("Updated \(arguments.slides.count) slides.")
    }

    struct ArrangeArguments: Decodable {
        var presentation: String?
        var order: [SlideReference]?
        var remove: [SlideReference]?
    }

    private func arrangeSlides(_ arguments: ArrangeArguments) async throws -> AssistantReply {
        let deck = try editableDeck(arguments.presentation)
        let count = try await edit(deck, "Folien geordnet", alwaysBackUp: true) { document in
            let slides = document.project.slides
            let removed = Set(try (arguments.remove ?? []).map { try $0.index(in: document.project) })
            let remaining = slides.indices.filter { !removed.contains($0) }
            let order = try arguments.order?.map { try $0.index(in: document.project) } ?? remaining
            guard order.sorted() == remaining else {
                let missing = Set(remaining).subtracting(order).sorted().map { String($0 + 1) }
                throw AssistantError(
                    "\"order\" must name every remaining slide once. Missing: \(missing.joined(separator: ", ")).")
            }
            document.project.slides = order.map { slides[$0] }
            return order.count
        }
        return .text("The presentation now has \(count) slides.")
    }

    // MARK: - Timers, devices, settings

    struct SettingsArguments: Decodable {
        var presentation: String?
        /// Objects are merged into the existing entry, null removes it.
        var timerGroups: [String: AnyJSON]?
        var timers: [String: AnyJSON]?
        var devices: [String: AnyJSON]?
        var fadeMs: Int?
        var resetResultsKey: AnyJSON?
    }

    private func updateSettings(_ arguments: SettingsArguments) async throws -> AssistantReply {
        let deck = try editableDeck(arguments.presentation)
        try await edit(deck, "Timer und Tasten angepasst") { document in
            try Self.merge(arguments.timerGroups, into: &document.project.timerGroups)
            try Self.merge(arguments.timers, into: &document.project.timers)
            try Self.merge(arguments.devices, into: &document.project.sources)
            for (id, timer) in arguments.timers ?? [:] {
                if timer.isNil {
                    document.project.removeTimer(id)
                } else if document.project.results[id] == nil {
                    document.project.results[id] = Double?.none
                }
            }
            if let fadeMs = arguments.fadeMs { document.project.settings.fadeMs = min(max(fadeMs, 0), 5000) }
            if let key = arguments.resetResultsKey {
                document.project.settings.resetResultsKey = key.isNil ? nil : try key.decoded(as: KeyList.self)
            }
        }
        return .text("Saved. Run check_presentation to find missing or conflicting keys.")
    }

    private static func merge<Value: Codable>(_ patch: [String: AnyJSON]?, into entries: inout [String: Value]) throws {
        for (id, change) in patch ?? [:] {
            guard case .object(let fields) = change else {
                guard change.isNil else { throw AssistantError("\"\(id)\" must be an object or null.") }
                entries[id] = nil
                continue
            }
            var merged = try entries[id].map { try AnyJSON(encoding: $0).objectValue ?? [:] } ?? [:]
            for (name, value) in fields {
                if value.isNil { merged.removeValue(forKey: name) } else { merged[name] = value }
            }
            entries[id] = try AnyJSON.object(merged).decoded(as: Value.self)
        }
    }

    // MARK: - Backups

    struct RestoreArguments: Decodable {
        var presentation: String?
        var backup: String
    }

    private func listBackups(_ arguments: DeckArguments) throws -> AssistantReply {
        let projectID = try deck(arguments.presentation).document.wrappedValue.project.projectId
        let names = DeckBackups.list(projectID: projectID).map { $0.deletingPathExtension().lastPathComponent }
        return .text(names.isEmpty ? "No backups yet." : names.joined(separator: "\n"))
    }

    private func restoreBackup(_ arguments: RestoreArguments) async throws -> AssistantReply {
        let deck = try editableDeck(arguments.presentation)
        let projectID = deck.document.wrappedValue.project.projectId
        let backup = DeckBackups.list(projectID: projectID)
            .first { $0.deletingPathExtension().lastPathComponent == arguments.backup }
        guard let backup else { throw AssistantError("There is no backup \"\(arguments.backup)\".") }
        let restored = try await Task.detached { try CuedeckDocument(archive: Data(contentsOf: backup)) }.value
        try await edit(deck, "Sicherung wiederhergestellt", alwaysBackUp: true) {
            $0 = $0.replaced(by: DeckPackage.Deck(project: restored.project, assets: restored.assets))
        }
        return .text("Restored \(arguments.backup).")
    }

    // MARK: - Helpers

    private func deck(_ id: String?) throws -> OpenDeck {
        let decks = OpenDecks.shared.decks
        guard let id else {
            guard decks.count < 2 else {
                throw AssistantError("Several presentations are open. Pass \"presentation\" from list_presentations.")
            }
            guard let deck = decks.first else {
                throw AssistantError("No presentation is open. Use list_presentations and open_presentation.")
            }
            return deck
        }
        guard let deck = decks.first(where: { $0.shortID == id.lowercased() }) else {
            throw AssistantError("No open presentation has the id \"\(id)\". Use list_presentations.")
        }
        return deck
    }

    private func editableDeck(_ id: String?) throws -> OpenDeck {
        let deck = try deck(id)
        try Self.requireEditable(deck)
        return deck
    }

    private static func requireEditable(_ deck: OpenDeck) throws {
        guard !deck.isPresenting() else {
            throw AssistantError("The user is presenting right now. Nothing can be changed until they stop.")
        }
        guard deck.canEdit() else { throw AssistantError("This presentation was shared for viewing only.") }
        guard OpenDecks.shared.decks.contains(where: { $0.id == deck.id }) else {
            throw AssistantError("The user closed the presentation.")
        }
    }

    /// Changes the whole document in one undo step, after saving a backup. Nothing changes if `change` throws.
    /// Changes that can lose slides or pictures always get their own backup.
    @discardableResult
    private func edit<Result>(
        _ deck: OpenDeck, _ actionName: String, alwaysBackUp: Bool = false,
        _ change: (inout CuedeckDocument) throws -> Result
    ) async throws -> Result {
        let original = deck.document.wrappedValue
        try await Task.detached {
            if alwaysBackUp || !DeckBackups.hasRecent(projectID: original.project.projectId) {
                try DeckBackups.save(original)
            }
        }.value
        // The user may have gone on working or started presenting meanwhile.
        try Self.requireEditable(deck)
        var updated = deck.document.wrappedValue
        let result = try change(&updated)
        deck.document.wrappedValue = updated
        deck.undoManager?.setActionName(actionName)
        deck.report("\(client): \(actionName)")
        DocumentSaving.documentChanged(updated)
        return result
    }

    private static func indices(_ numbers: [Int], in project: ProjectModel) throws -> [Int] {
        try numbers.map { number in
            guard project.slides.indices.contains(number - 1) else {
                throw AssistantError(
                    "There is no slide \(number); the presentation has \(project.slides.count) slides.")
            }
            return number - 1
        }
    }

    private func json(_ value: some Encodable) throws -> AssistantReply {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return .text(String(decoding: try encoder.encode(value), as: UTF8.self))
    }
}
