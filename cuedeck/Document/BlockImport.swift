import Foundation

/// Blocks, timers and sources loaded from a separate JSON file, e.g. positions measured in Figma.
/// Slides are addressed by their number as shown in the slide list ("2", "32"), because slide ids are UUIDs.
nonisolated struct BlockImport: Decodable {
    var slides: [String: [Block]]?
    var timerGroups: [String: TimerGroup]?
    var timers: [String: TimerDef]?
    var sources: [String: SourceSlot]?
    var resetResultsKey: KeyList?

    enum ImportError: LocalizedError {
        case unreadable(String)
        case noSuchSlide(String, Int)

        var errorDescription: String? {
            switch self {
            case .unreadable(let reason): "Die Datei lässt sich nicht lesen: \(reason)"
            case .noSuchSlide(let number, let count):
                "Folie \(number) gibt es nicht (das Projekt hat \(count) Folien)."
            }
        }
    }

    static func decode(_ data: Data) throws -> BlockImport {
        do {
            return try JSONDecoder().decode(BlockImport.self, from: data)
        } catch let error as DecodingError {
            throw ImportError.unreadable(Self.describe(error))
        }
    }

    /// Replaces the blocks of every listed slide and every section present in the file; the rest stays.
    /// Returns the number of blocks imported.
    func apply(to project: inout ProjectModel) throws -> Int {
        var updated = project
        var count = 0
        for (number, blocks) in slides ?? [:] {
            guard let index = Int(number).map({ $0 - 1 }), updated.slides.indices.contains(index) else {
                throw ImportError.noSuchSlide(number, updated.slides.count)
            }
            updated.slides[index].blocks = blocks
            count += blocks.count
        }
        if let timerGroups { updated.timerGroups = timerGroups }
        if let timers {
            updated.timers = timers
            for id in timers.keys where updated.results[id] == nil { updated.results[id] = Double?.none }
        }
        if let sources { updated.sources = sources }
        if let resetResultsKey { updated.settings.resetResultsKey = resetResultsKey }
        project = updated
        return count
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .dataCorrupted(let context), .keyNotFound(_, let context), .typeMismatch(_, let context),
            .valueNotFound(_, let context):
            let path = context.codingPath.map(\.stringValue).joined(separator: ".")
            return path.isEmpty ? context.debugDescription : "\(path): \(context.debugDescription)"
        @unknown default:
            return error.localizedDescription
        }
    }
}
