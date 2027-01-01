import SwiftUI

/// Shows the start window when no presentation is open, instead of the system's open panel. As the app's only
/// delegate it also starts what runs for the whole app.
final class StartWindow: NSObject, NSApplicationDelegate {
    static let id = "start"
    /// Set by the first window, because only views can open SwiftUI windows.
    static var open: (() -> Void)?
    static var openNew: ((CuedeckDocument) -> Void)?

    /// Called when a document window closes. The document leaves the controller only afterwards.
    static func documentClosed() {
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if NSDocumentController.shared.documents.isEmpty { open?() }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DocumentAutosave.takeOver()
        AssistantServer.start()
        Task { await recoverUnsaved() }
    }

    func applicationWillTerminate(_ notification: Notification) { DocumentSaving.stopAll() }

    /// Reopens presentations that were never saved to a file and were open when the app crashed. Those with a file are
    /// recovered when the file opens.
    private func recoverUnsaved() async {
        // The system may bring back windows itself; they take their working folders first.
        try? await Task.sleep(for: .seconds(2))
        for projectID in await Task.detached(operation: { WorkingCopyLeftover.cleanUp() }).value {
            var document = CuedeckDocument()
            document.project.projectId = projectID
            Self.openNew?(document)
        }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }

    /// A click on the Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard !hasVisibleWindows, NSDocumentController.shared.documents.isEmpty, let open = Self.open else {
            return true
        }
        open()
        return false
    }
}
