import AppKit

/// Copies of a presentation from before an AI changed it, next to undo, which ends when the window closes. Also keeps
/// what would otherwise be lost when two states of a presentation meet after a crash.
nonisolated enum DeckBackups {
    enum Kept: String {
        case file = "Stand der Datei"
        case workingCopy = "Stand der Arbeitskopie"
    }

    private static let maxCount = 10

    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Cuedeck/Backups", directoryHint: .isDirectory)
    }

    /// Newest first.
    static func list(projectID: String) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder(projectID), includingPropertiesForKeys: nil)
        return (files ?? []).filter { $0.pathExtension == "cuedeck" }
            .sorted { sortKey($0) > sortKey($1) }
    }

    /// Small changes come in series; a copy for each would soon push out the one from before the first change.
    static func hasRecent(projectID: String) -> Bool {
        guard let newest = list(projectID: projectID).first(where: { !isKept($0) }),
            let date = try? newest.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return false }
        return date.timeIntervalSinceNow > -300
    }

    static func save(_ document: CuedeckDocument) throws {
        try write(document.archive(), name: timestamp, projectID: document.project.projectId)
        let own = list(projectID: document.project.projectId).filter { !isKept($0) }
        for old in own.dropFirst(maxCount) { try? FileManager.default.removeItem(at: old) }
    }

    /// Never removed by later backups.
    static func keep(_ document: CuedeckDocument, as kind: Kept) throws {
        try write(document.archive(), name: "\(timestamp) \(kind.rawValue)", projectID: document.project.projectId)
    }

    /// A file in the old format, once per presentation.
    static func keepOriginal(_ archive: Data, projectID: String) throws {
        let name = "Original im alten Format"
        guard !list(projectID: projectID).contains(where: { $0.lastPathComponent == "\(name).cuedeck" }) else { return }
        try write(archive, name: name, projectID: projectID)
    }

    private static func write(_ archive: Data, name: String, projectID: String) throws {
        let folder = folder(projectID)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try archive.write(to: folder.appending(path: "\(name).cuedeck"), options: .atomic)
    }

    private static var timestamp: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        return formatter.string(from: .now)
    }

    /// Names start with the date, except that of the original, which is the oldest.
    private static func sortKey(_ url: URL) -> String {
        url.lastPathComponent.hasPrefix("Original") ? "" : url.lastPathComponent
    }

    private static func isKept(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.contains(Kept.file.rawValue) || name.contains(Kept.workingCopy.rawValue)
            || name.hasPrefix("Original")
    }

    @MainActor static func showInFinder() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectID = ActiveDocument.shared.project?.projectId
        let newest = projectID.flatMap { list(projectID: $0).first }
        NSWorkspace.shared.activateFileViewerSelecting([newest ?? directory])
    }

    private static func folder(_ projectID: String) -> URL {
        let safe = projectID.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return directory.appending(path: safe, directoryHint: .isDirectory)
    }
}
