import AppKit

/// Copies of a presentation from before an AI changed it, next to undo, which ends when the window closes.
nonisolated enum DeckBackups {
    private static let maxCount = 10

    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Cuedeck/Backups", directoryHint: .isDirectory)
    }

    /// Newest first.
    static func list(projectID: String) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder(projectID), includingPropertiesForKeys: nil)
        return (files ?? []).filter { $0.pathExtension == "cuedeck" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Small changes come in series; a copy for each would soon push out the one from before the first change.
    static func hasRecent(projectID: String) -> Bool {
        guard let newest = list(projectID: projectID).first,
            let date = try? newest.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return false }
        return date.timeIntervalSinceNow > -300
    }

    static func save(_ document: CuedeckDocument) throws {
        let folder = folder(document.project.projectId)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        let name = "\(formatter.string(from: .now)).cuedeck"
        try document.archive().write(to: folder.appending(path: name), options: .atomic)
        for old in list(projectID: document.project.projectId).dropFirst(maxCount) {
            try? FileManager.default.removeItem(at: old)
        }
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
