import CryptoKit
import Foundation
import OSLog

nonisolated private let log = Logger(subsystem: "ch.josia.cuedeck", category: "WorkingCopy")

/// The unpacked files of an open presentation in Application Support (`Cuedeck/Working/<random id>/`). Every change goes
/// there at once, as the few small files it concerns; the .cuedeck file is packed only now and then. After a crash the
/// folder has the newest state (see `WorkingCopyLeftover`).
///
/// All work runs on a queue of its own, one after the other, so the UI never waits for the disk.
nonisolated final class WorkingCopy: @unchecked Sendable {
    /// A state of the .cuedeck file and the working folder's content at that moment.
    struct KnownFile: Codable, Equatable {
        var hash: String
        var content: String
    }

    /// `record.json`, written last, so a folder without it is incomplete.
    struct Record: Codable {
        var projectId: String
        /// nil for a presentation that was never saved.
        var filePath: String?
        /// What the .cuedeck file may look like. More than one while it is not known whether a save arrived.
        var known: [KnownFile]
        var startedAt: Date
    }

    static let recordFile = "record.json"
    static let lockFile = "lock"
    static let syncFile = "sync.json"
    static let contentFolder = "content/"

    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Cuedeck/Working", directoryHint: .isDirectory)
    }

    let packedMedia = PackedMedia()

    private let queue = DispatchQueue(label: "ch.josia.cuedeck.working-copy", qos: .userInitiated)
    /// The .cuedeck file the presentation was read from.
    let source: Data?

    // Only used on `queue`.
    private var folder: URL?
    private var lock: FolderLock?
    private var record: Record?
    private var written: DeckPackage.Deck?
    /// Hashes of the files in the folder except media, whose names say it all.
    private var fileHashes: [String: String] = [:]
    private var known: [KnownFile] = []
    private var syncData: Data?
    private var onFailure: (@Sendable (String) -> Void)?

    init(source: Data?) {
        self.source = source
    }

    var sourceHash: String? { source.map(MediaPath.hash) }

    // MARK: - Life

    /// Creates the folder. `opened` is the state in the .cuedeck file, `document` a newer one after a crash.
    /// `onReady` runs once everything is on disk.
    func start(
        _ document: CuedeckDocument, opened: CuedeckDocument, fileURL: URL?, syncData: Data?,
        onFailure: @escaping @Sendable (String) -> Void, onReady: @escaping @Sendable () -> Void
    ) {
        queue.async { [self] in
            guard folder == nil else { return }
            self.onFailure = onFailure
            do {
                if let hash = sourceHash {
                    let content = Self.digest(Self.hashes(of: try opened.files()))
                    known.insert(KnownFile(hash: hash, content: content), at: 0)
                }
                let folder = Self.directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
                try FileManager.default.createDirectory(
                    at: folder.appending(path: Self.contentFolder), withIntermediateDirectories: true)
                lock = FolderLock(folder)
                self.folder = folder
                try write(document.deck)
                if let syncData { try keep(syncData) }
                record = Record(
                    projectId: document.project.projectId, filePath: fileURL?.path, known: known, startedAt: .now)
                try writeRecord()
                onReady()
            } catch {
                fail(error)
            }
        }
    }

    /// Writes what differs from the last state. Returns at once.
    func update(_ document: CuedeckDocument) {
        queue.async { [self] in
            guard folder != nil else { return }
            do { try write(document.deck) } catch { fail(error) }
        }
    }

    /// Takes over new results from the journal.
    func updateResults() {
        queue.async { [self] in
            guard folder != nil, let written else { return }
            do { try write(written) } catch { fail(error) }
        }
    }

    /// Whether the .cuedeck file holds everything asked for so far.
    func isFileCurrent() async -> Bool {
        await withCheckedContinuation { continuation in
            // With more than one known state it is not certain that the last one arrived.
            queue.async { [self] in continuation.resume(returning: isSaved && known.count == 1) }
        }
    }

    func fileMoved(to fileURL: URL?) {
        queue.async { [self] in
            guard record != nil, record?.filePath != fileURL?.path else { return }
            record?.filePath = fileURL?.path
            do { try writeRecord() } catch { fail(error) }
        }
    }

    /// Notes the file that is about to be written, before it is, so that it is recognized even after a crash right then.
    func willSave(_ data: Data, files: [String: Data]) {
        let hashes = Self.hashes(of: files)
        let file = KnownFile(hash: MediaPath.hash(of: data), content: Self.digest(hashes))
        queue.sync {
            known.removeAll { $0.hash == file.hash }
            known = known.suffix(2) + [file]
            guard record != nil else { return }
            record?.known = known
            do { try writeRecord() } catch { fail(error) }
        }
    }

    /// The last save arrived. Online presentations then also get their record next to the file.
    func didSave() {
        queue.async { [self] in
            guard record != nil, let last = known.last else { return }
            do {
                if known.count > 1 {
                    known = [last]
                    record?.known = known
                    try writeRecord()
                }
                try exportSyncData()
            } catch {
                fail(error)
            }
        }
    }

    /// Ends the work on a closed presentation. `isDiscarded` says that the user did not want to keep the last changes.
    func finish(isDiscarded: Bool) {
        queue.sync {
            guard let folder else { return }
            defer {
                self.folder = nil
                lock = nil
            }
            guard isSaved || isDiscarded || record?.filePath == nil else {
                log.error("The presentation was closed before its last changes were saved; keeping the working copy.")
                return
            }
            do {
                try exportSyncData()
                try FileManager.default.removeItem(at: folder)
            } catch {
                log.error("Removing the working copy failed: \(error.localizedDescription)")
            }
        }
    }

    /// The common state with the online presentation (`OnlineFiles.SyncRecord`). It belongs to the content in this
    /// folder and reaches the place next to the .cuedeck file only together with that content.
    func keepSyncData(_ data: Data) {
        queue.async { [self] in
            guard folder != nil else { return }
            do {
                try keep(data)
                if known.count == 1 { try exportSyncData() }
            } catch {
                fail(error)
            }
        }
    }

    /// Waits until everything asked for so far is on disk.
    func flush() { queue.sync {} }

    /// For tests.
    var currentFolder: URL? { queue.sync { folder } }

    // MARK: - Writing

    private func write(_ deck: DeckPackage.Deck) throws {
        guard let folder else { return }
        let content = folder.appending(path: Self.contentFolder)
        var new = deck
        new.project.adoptResults(from: ResultsJournal.load(projectId: new.project.projectId, fileURL: nil))
        for (index, id) in SlideID.safe(new.project.slides.map(\.id)).enumerated() {
            new.project.slides[index].id = id
        }
        let old = written
        // Until all is written, the folder matches neither state, so after a failure the next attempt writes all.
        written = nil

        // The order matters for a crash in between: first what is referred to, then the references.
        try writeAssets(&new.assets, old: old?.assets ?? [:], in: content)
        let oldSlides = Dictionary(
            (old?.project.slides ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var expected = Set(new.assets.keys).union([DeckPackage.presentationFile, DeckPackage.resultsFile])
        for slide in new.project.slides {
            let isChanged = oldSlides[slide.id] != slide
            // Encoding all slides on every change would be wasted work.
            guard isChanged || slide.damagedContent != nil else {
                expected.insert(DeckPackage.slideFile(slide.id))
                continue
            }
            for (path, data) in try DeckPackage.slideFiles(slide) {
                expected.insert(path)
                try write(data, to: path, in: content)
            }
        }
        try write(
            DeckPackage.data(DeckPackage.results(of: new.project)), to: DeckPackage.resultsFile, in: content)
        try write(
            DeckPackage.data(DeckPackage.header(of: new.project)), to: DeckPackage.presentationFile, in: content)
        for path in fileHashes.keys where !expected.contains(path) { try remove(path, in: content) }
        written = new
    }

    /// Media that are no longer part of the presentation stay in the folder until it is closed: undo may need them, and
    /// each is written only once.
    private func writeAssets(_ assets: inout [String: Data], old: [String: Data], in content: URL) throws {
        for (path, data) in assets where Self.isSafePath(path) {
            if MediaPath.hash(in: path) != nil {
                if old[path] == nil { try write(data, to: path, in: content) }
            } else if old[path] != data {
                // A name that the file system refuses must not stop everything else; the .cuedeck file still has it.
                do {
                    try write(data, to: path, in: content)
                } catch {
                    log.error("Cannot unpack \(path): \(error.localizedDescription)")
                }
            }
        }
        for (path, data) in old where assets[path] == nil && MediaPath.hash(in: path) != nil { assets[path] = data }
    }

    private func write(_ data: Data, to path: String, in content: URL) throws {
        let isMedia = MediaPath.hash(in: path) != nil
        let hash = isMedia ? "" : MediaPath.hash(of: data)
        if !isMedia, fileHashes[path] == hash { return }
        let url = content.appending(path: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        if !isMedia { fileHashes[path] = hash }
        log.debug("Wrote \(path) (\(data.count) bytes)")
    }

    private func remove(_ path: String, in content: URL) throws {
        guard fileHashes.removeValue(forKey: path) != nil else { return }
        try FileManager.default.removeItem(at: content.appending(path: path))
    }

    private func writeRecord() throws {
        guard let folder, let record else { return }
        try JSONEncoder().encode(record).write(to: folder.appending(path: Self.recordFile), options: .atomic)
    }

    private func keep(_ data: Data) throws {
        guard let folder else { return }
        try data.write(to: folder.appending(path: Self.syncFile), options: .atomic)
        syncData = data
    }

    /// The .cuedeck file holds what this folder holds.
    private var isSaved: Bool { known.last?.content == Self.digest(fileHashes) }

    private func exportSyncData() throws {
        guard isSaved, let syncData, let filePath = record?.filePath else { return }
        let target = URL(filePath: filePath).deletingLastPathComponent().appending(path: Self.syncFile)
        try syncData.write(to: target, options: .atomic)
    }

    private func fail(_ error: any Error) {
        log.error("Writing the working copy failed: \(error.localizedDescription)")
        onFailure?(error.localizedDescription)
    }

    // MARK: - Comparing

    /// Archives from elsewhere may hold any name; nothing may be written outside the folder.
    static func isSafePath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return !path.contains("\0") && parts.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    static func hashes(of files: [String: Data]) -> [String: String] {
        files.filter { MediaPath.hash(in: $0.key) == nil && isSafePath($0.key) }.mapValues(MediaPath.hash)
    }

    /// Equal for equal content. Media are not part of it, because the JSON files name them by their hash.
    static func digest(_ hashes: [String: String]) -> String {
        let list = hashes.sorted { $0.key < $1.key }.map { "\($0.key)\n\($0.value)\n" }.joined()
        return MediaPath.hash(of: Data(list.utf8))
    }
}

/// Marks a working folder as in use. The system releases the lock when the process ends, however that happens, and it
/// also works between two running copies of the app.
nonisolated final class FolderLock: Sendable {
    private let descriptor: Int32

    /// nil if the folder is in use.
    init?(_ folder: URL) {
        let path = folder.appending(path: WorkingCopy.lockFile).path
        descriptor = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return nil }
        // deinit closes the file, also after a failed init.
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { return nil }
    }

    deinit { close(descriptor) }
}
