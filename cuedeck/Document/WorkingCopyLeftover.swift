import Foundation
import OSLog

nonisolated private let log = Logger(subsystem: "ch.josia.cuedeck", category: "WorkingCopyLeftover")

/// The working folder of a presentation that was not closed properly, usually because the app crashed.
nonisolated final class WorkingCopyLeftover: Sendable {
    /// What to do with a leftover when its presentation opens.
    enum Outcome {
        /// Everything in it is in the .cuedeck file, or the file was replaced and the folder holds nothing of its own.
        case obsolete
        /// The .cuedeck file is the one Cuedeck wrote last, and the folder is newer.
        case newer(DeckPackage.Deck)
        /// The file was changed elsewhere, and the folder has changes that are in no file.
        case conflict(DeckPackage.Deck)
        case unreadable
    }

    let record: WorkingCopy.Record
    let syncData: Data?
    private let folder: URL
    private let lock: FolderLock

    private init(record: WorkingCopy.Record, folder: URL, lock: FolderLock) {
        self.record = record
        self.folder = folder
        self.lock = lock
        syncData = try? Data(contentsOf: folder.appending(path: WorkingCopy.syncFile))
    }

    /// Leftovers that no running copy of the app uses, the newest first.
    static func all() -> [WorkingCopyLeftover] {
        let folders =
            (try? FileManager.default.contentsOfDirectory(
                at: WorkingCopy.directory, includingPropertiesForKeys: [.creationDateKey])) ?? []
        return folders.compactMap { folder in
            guard let lock = FolderLock(folder) else { return nil }
            guard let data = try? Data(contentsOf: folder.appending(path: WorkingCopy.recordFile)),
                let record = try? JSONDecoder().decode(WorkingCopy.Record.self, from: data)
            else {
                // Without a record the presentation was still being unpacked and nothing had been changed.
                let created = try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate
                if let created, created.timeIntervalSinceNow < -60 { try? FileManager.default.removeItem(at: folder) }
                return nil
            }
            return WorkingCopyLeftover(record: record, folder: folder, lock: lock)
        }
        .sorted { $0.record.startedAt > $1.record.startedAt }
    }

    /// Whether this folder belongs to the presentation that is being opened. A file that was moved or renamed after the
    /// crash is recognized by its content.
    func belongs(toFile fileURL: URL?, hash: String?, projectId: String) -> Bool {
        if let filePath = record.filePath {
            if let fileURL, Self.isSameFile(filePath, fileURL) { return true }
            guard !FileManager.default.fileExists(atPath: filePath) else { return false }
        } else if fileURL == nil {
            return record.projectId == projectId
        }
        return fileURL != nil && record.projectId == projectId && record.known.contains { $0.hash == hash }
    }

    /// `hash` is that of the file being opened, `opened` its content.
    func outcome(hash: String?, opened: CuedeckDocument) -> Outcome {
        guard let files = files(), let deck = try? DeckPackage.read(ZipArchive.Contents(entries: files)) else {
            log.error("The working copy \(self.folder.lastPathComponent) cannot be read.")
            return .unreadable
        }
        let content = WorkingCopy.digest(WorkingCopy.hashes(of: files))
        if let file = record.known.first(where: { $0.hash == hash }) {
            return file.content == content ? .obsolete : .newer(deck)
        }
        // A presentation without a file has nothing that could be newer.
        if hash == nil { return .newer(deck) }
        let openedFiles = (try? opened.files()).map(WorkingCopy.hashes).map(WorkingCopy.digest)
        let isSaved = record.known.count == 1 && record.known[0].content == content
        return isSaved || openedFiles == content ? .obsolete : .conflict(deck)
    }

    func remove() {
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            log.error("Removing a working copy failed: \(error.localizedDescription)")
        }
    }

    /// Tidies up after launch and returns the unsaved presentations without a file, which nobody else would open again.
    static func cleanUp() -> [String] {
        all().compactMap { leftover in
            let content = leftover.files().map(WorkingCopy.hashes).map(WorkingCopy.digest)
            guard let filePath = leftover.record.filePath else {
                guard content != nil, leftover.hasSlides else {
                    leftover.remove()
                    return nil
                }
                return leftover.record.projectId
            }
            let isSaved = leftover.record.known.count == 1 && leftover.record.known[0].content == content
            // A removed online presentation leaves nothing to go back to.
            let isGone =
                OnlineFiles.deckID(of: URL(filePath: filePath)) != nil
                && !FileManager.default.fileExists(atPath: filePath)
            if isSaved || isGone { leftover.remove() }
            return nil
        }
    }

    private var hasSlides: Bool {
        guard let files = files(), let deck = try? DeckPackage.read(ZipArchive.Contents(entries: files)) else {
            return true
        }
        return !deck.project.slides.isEmpty
    }

    private func files() -> [String: Data]? {
        let root = folder.appending(path: WorkingCopy.contentFolder).standardizedFileURL
        guard let paths = FileManager.default.enumerator(atPath: root.path) else { return nil }
        var files: [String: Data] = [:]
        for case let path as String in paths {
            let url = root.appending(path: path)
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            // Media stay on disk until they are shown.
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
            files[path] = data
        }
        return files
    }

    private static func isSameFile(_ path: String, _ url: URL) -> Bool {
        URL(filePath: path).resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
    }
}
