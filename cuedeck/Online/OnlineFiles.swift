import Foundation

/// Local copies of online presentations, one folder per deck with a normal .cuedeck file and `sync.json`. Editing
/// and presenting always use the copy, so they work without internet.
nonisolated enum OnlineFiles {
    /// The state both sides last agreed on; own and other people's changes are relative to it.
    struct SyncRecord: Codable {
        var base: OnlineContent
        var revision: Int
        var role: OnlineRole
        /// Renaming the file renames the presentation. Names with characters a file cannot have differ from the
        /// start, so only a change of the file name counts.
        var fileName: String
    }

    private static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Cuedeck/Online", directoryHint: .isDirectory)
    }

    static func folder(for deckID: UUID) -> URL {
        directory.appending(path: deckID.uuidString.lowercased(), directoryHint: .isDirectory)
    }

    /// The deck a document belongs to, or nil for a normal file.
    static func deckID(of fileURL: URL?) -> UUID? {
        guard let folder = fileURL?.deletingLastPathComponent().standardizedFileURL else { return nil }
        guard folder.deletingLastPathComponent().path == directory.standardizedFileURL.path else { return nil }
        return UUID(uuidString: folder.lastPathComponent)
    }

    /// Decks with a folder on this Mac.
    static func deckIDs() -> [UUID] {
        let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path)
        return names?.compactMap(UUID.init(uuidString:)) ?? []
    }

    static func localCopy(of deckID: UUID) -> URL? {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder(for: deckID), includingPropertiesForKeys: nil)
        guard record(for: deckID) != nil else { return nil }
        return files?.first { $0.pathExtension == "cuedeck" }
    }

    static func record(for deckID: UUID) -> SyncRecord? {
        guard let data = try? Data(contentsOf: recordURL(deckID)) else { return nil }
        return try? JSONDecoder().decode(SyncRecord.self, from: data)
    }

    /// Only for a new copy; later the working folder brings the record here together with the file (`WorkingCopy`).
    private static func write(_ record: SyncRecord, for deckID: UUID) throws {
        try JSONEncoder().encode(record).write(to: recordURL(deckID), options: .atomic)
    }

    static func create(
        _ deckID: UUID, content: OnlineContent, revision: Int, role: OnlineRole, media: [String: Data]
    ) throws -> URL {
        var document = CuedeckDocument()
        document.project.projectId = deckID.uuidString.lowercased()
        document = content.applied(to: document, media: media)
        let fileName = safeName(content.name)
        let url = folder(for: deckID).appending(path: "\(fileName).cuedeck")
        try FileManager.default.createDirectory(at: folder(for: deckID), withIntermediateDirectories: true)
        try document.archive().write(to: url, options: .atomic)
        try write(SyncRecord(base: content, revision: revision, role: role, fileName: fileName), for: deckID)
        return url
    }

    static func remove(_ deckID: UUID) throws {
        let folder = folder(for: deckID)
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }

    static func content(of document: CuedeckDocument, fileURL: URL, record: SyncRecord) -> OnlineContent {
        let fileName = fileURL.deletingPathExtension().lastPathComponent
        var content = OnlineContent(
            name: fileName == record.fileName ? record.base.name : fileName, document: document)
        // A damaged slide must not replace the good one online; the next download repairs it here.
        for (index, slide) in document.project.slides.enumerated() where slide.isUntouchedDamage {
            guard let good = record.base.slides.first(where: { $0.slide.id == slide.id }) else { continue }
            content.slides[index] = good
        }
        return content
    }

    private static func recordURL(_ deckID: UUID) -> URL {
        folder(for: deckID).appending(path: WorkingCopy.syncFile)
    }

    private static func safeName(_ name: String) -> String {
        let safe = name.map { "/:\\".contains($0) ? "-" : String($0) }.joined().prefix(100)
        return safe.isEmpty || safe.hasPrefix(".") ? "Präsentation" : String(safe)
    }
}
