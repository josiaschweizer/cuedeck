import AppKit
import UniformTypeIdentifiers

nonisolated extension UTType {
    /// Must match `UTExportedTypeDeclarations` in Cuedeck-Info.plist.
    static let cuedeckElements = UTType(exportedAs: "ch.josia.cuedeck.elements")
}

/// Copied blocks with everything they need in another presentation.
nonisolated struct BlockClipboard: Codable {
    static let pasteboardType = NSPasteboard.PasteboardType(UTType.cuedeckElements.identifier)

    var blocks: [Block]
    /// Their animations.
    var animations: [SlideAnimation]
    var media: [String: Data]
    var timers: [String: TimerDef]
    var timerGroups: [String: TimerGroup]
    var sources: [String: SourceSlot]

    @MainActor init(_ blocks: [Block], on slide: Slide?, from document: CuedeckDocument) {
        self.blocks = blocks
        let ids = Set(blocks.map(\.id))
        animations = slide?.animations.filter { ids.contains($0.element) } ?? []
        let project = document.project
        let paths = (try? JSONValue(encoding: blocks)).map(MediaPath.references) ?? []
        media = document.assets.filter { paths.contains($0.key) }
        let used = blocks.reduce(into: Set<String>()) { $0.formUnion(BlockRegistry.timers(of: $1)) }
        let timers = project.timers.filter { used.contains($0.key) }
        self.timers = timers
        timerGroups = project.timerGroups.filter { id, _ in timers.values.contains { $0.group == id } }
        let usedSources = blocks.reduce(into: Set<String>()) { $0.formUnion(BlockRegistry.sources(of: $1)) }
        sources = project.sources.filter { usedSources.contains($0.key) }
    }

    /// With plain text for other apps.
    @MainActor var itemProvider: NSItemProvider {
        let provider = NSItemProvider()
        let texts = blocks.compactMap { BlockRegistry.definition(for: $0)?.plainText(of: $0) }
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.cuedeckElements.identifier, visibility: .ownProcess
        ) { completion in
            completion(try? JSONEncoder().encode(self), nil)
            return nil
        }
        if !texts.isEmpty { provider.registerObject(texts.joined(separator: "\n") as NSString, visibility: .all) }
        return provider
    }

    static func read(from pasteboard: NSPasteboard = .general) -> BlockClipboard? {
        pasteboard.data(forType: pasteboardType).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }
}
