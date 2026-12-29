import AppKit

/// Folders the user has opened for AI apps. The sandbox only allows files the user picked, so the first use of a
/// folder shows a dialog; afterwards a bookmark keeps the permission.
final class FolderAccess {
    static let shared = FolderAccess()

    private static let defaultsKey = "assistantFolders"

    private enum Question {
        case open
        /// nil if the user declined.
        case answered(URL?)
    }

    private var question: Question?

    private init() {
        for bookmark in UserDefaults.standard.array(forKey: Self.defaultsKey) as? [Data] ?? [] {
            var isStale = false
            let url = try? URL(
                resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil,
                bookmarkDataIsStale: &isStale)
            // Never stopped again: documents in the folder stay open and save there.
            _ = url?.startAccessingSecurityScopedResource()
        }
    }

    /// The file or folder at `path` once Cuedeck may read it. Asks the user if needed.
    func url(at path: String, client: String) async throws -> URL {
        let url = try Self.url(from: path)
        if isReadable(url) { return url }
        let chosen = try await askUser(for: url, client: client)
        guard isReadable(url) else {
            throw AssistantError(
                "Nothing readable at \(url.path). The user allowed the folder \(chosen.path); use a path in there.")
        }
        return url
    }

    private static func url(from path: String) throws -> URL {
        var path = path
        // In the sandbox "~" would be the app's container.
        if path.hasPrefix("~/"), let home = getpwuid(getuid())?.pointee.pw_dir {
            path = String(cString: home) + path.dropFirst()
        }
        guard path.hasPrefix("/") else { throw AssistantError("Use an absolute path, not \"\(path)\".") }
        return URL(filePath: path).standardizedFileURL
    }

    private func isReadable(_ url: URL) -> Bool {
        FileManager.default.isReadableFile(atPath: url.path)
    }

    private func askUser(for url: URL, client: String) async throws -> URL {
        if question == nil { showPanel(for: url, client: client) }
        // AI apps give up after about a minute, so the call ends earlier; the dialog stays and the next call waits on.
        for _ in 0..<225 {
            if case .answered(let folder) = question {
                question = nil
                guard let folder else { throw AssistantError("The user did not allow access to \(url.path).") }
                return folder
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw AssistantError(
            "Cuedeck is asking the user for access to this folder. Tell the user to confirm the dialog in Cuedeck, "
                + "then call this tool again.")
    }

    private func showPanel(for url: URL, client: String) {
        question = .open
        let folder = url.pathExtension.isEmpty ? url : url.deletingLastPathComponent()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = folder
        panel.message = "\(client) möchte den Ordner «\(folder.lastPathComponent)» lesen und darin sichern."
        panel.prompt = "Erlauben"
        // The user is in the AI app at this moment.
        panel.level = .floating
        NSApp.activate()
        panel.begin { [self] response in
            let chosen = response == .OK ? panel.url : nil
            if let chosen { remember(chosen) }
            question = .answered(chosen)
        }
    }

    private func remember(_ folder: URL) {
        guard let bookmark = try? folder.bookmarkData(options: .withSecurityScope) else { return }
        let known = UserDefaults.standard.array(forKey: Self.defaultsKey) as? [Data] ?? []
        UserDefaults.standard.set(known + [bookmark], forKey: Self.defaultsKey)
        _ = folder.startAccessingSecurityScopedResource()
    }
}
