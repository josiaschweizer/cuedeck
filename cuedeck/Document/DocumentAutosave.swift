import AppKit
import OSLog

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "DocumentAutosave")

/// Asks AppKit to autosave a document now instead of at its own pace, so stopped times also reach
/// the .cuedeck file quickly. `ResultsJournal` stays the safety net if this does not happen.
enum DocumentAutosave {
    static func request(for fileURL: URL?) {
        guard let fileURL else { return }
        // SwiftUI hands the changed value to the NSDocument asynchronously; wait for that first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard let document = NSDocumentController.shared.documents.first(where: { $0.fileURL == fileURL }),
                document.hasUnautosavedChanges
            else { return }
            document.autosave(withImplicitCancellability: false) { error in
                if let error { log.error("Autosave failed: \(error.localizedDescription)") }
            }
        }
    }
}
