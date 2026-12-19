import Foundation
import OSLog

nonisolated private let log = Logger(subsystem: "ch.josia.cuedeck", category: "ResultsJournal")

/// Crash-safe copy of the timer results, written synchronously on every stop.
///
/// The document's own autosave runs at a moment AppKit chooses and rewrites the whole ZIP with all slides.
/// A tiny JSON file per project in Application Support is on disk within a millisecond. When a project
/// opens and its journal has a higher revision than the file, the journal's results are taken over.
nonisolated enum ResultsJournal {
    struct Record: Codable, Equatable {
        var projectId: String
        var revision: Int
        var results: [String: Double?]
        /// Fallback lookup when the file was never saved with this project id.
        var filePath: String?
        var savedAt: Date
    }

    static func save(_ record: Record) {
        guard let url = url(for: record.projectId) else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(record).write(to: url, options: .atomic)
        } catch {
            log.error("Saving results journal failed: \(error.localizedDescription)")
        }
    }

    static func load(projectId: String, fileURL: URL?) -> Record? {
        if let url = url(for: projectId), let record = read(url) { return record }
        guard let path = fileURL?.path, let directory else { return nil }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap(read)
            .filter { $0.filePath == path }
            .max { $0.savedAt < $1.savedAt }
    }

    private static var directory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Cuedeck/Results", directoryHint: .isDirectory)
    }

    private static func url(for projectId: String) -> URL? {
        let safe = projectId.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        guard !safe.isEmpty else { return nil }
        return directory?.appending(path: "\(safe).json")
    }

    private static func read(_ url: URL) -> Record? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Record.self, from: data)
    }
}
