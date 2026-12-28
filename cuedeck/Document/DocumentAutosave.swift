import AppKit
import OSLog

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "DocumentAutosave")

/// Marks a document as changed and autosaves it now instead of at AppKit's pace, so stopped times reach the
/// .cuedeck file quickly. Results are not part of the document value (see `ResultsStore`), so the document would
/// otherwise not know it has something to save. `ResultsJournal` stays the safety net if this does not happen;
/// a document that was never saved has no file URL and relies on the journal alone.
enum DocumentAutosave {
    /// `onSaved` runs only after the file was written.
    static func request(for fileURL: URL?, onSaved: (() -> Void)? = nil) {
        guard let fileURL,
            let document = NSDocumentController.shared.documents.first(where: { $0.fileURL == fileURL })
        else { return }
        // A change count bump outside the undo manager: no undo step, but the document saves.
        document.updateChangeCount(.changeDone)
        document.autosave(withImplicitCancellability: false) { error in
            if let error {
                log.error("Autosave failed: \(error.localizedDescription)")
            } else {
                onSaved?()
            }
        }
    }
}
