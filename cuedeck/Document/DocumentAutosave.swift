import AppKit
import OSLog

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "DocumentAutosave")

/// Decides when the .cuedeck file is written. The newest state is always in the working folder (see `WorkingCopy`), so
/// packing the whole file can wait for a quiet moment; ⌘S and closing save at once as usual.
enum DocumentAutosave {
    /// AppKit would save at its own pace, also in the middle of work. Saving on closing and quitting is not affected.
    static func takeOver() {
        NSDocumentController.shared.autosavingDelay = 0
    }

    /// For changes the document would otherwise not know about: results are not part of its value (see `ResultsStore`),
    /// and SwiftUI tells it late while its window is hidden. A change count bump outside the undo manager is no undo step.
    static func markChanged(_ fileURL: URL?) {
        document(at: fileURL)?.updateChangeCount(.changeDone)
    }

    static func hasChanges(_ fileURL: URL?) -> Bool {
        document(at: fileURL)?.hasUnautosavedChanges ?? false
    }

    /// Writes the file now. `onSaved` runs only if that worked.
    static func save(_ fileURL: URL?, onSaved: @escaping () -> Void) {
        guard let document = document(at: fileURL) else { return }
        // While the window is hidden, SwiftUI does not tell the document about changes.
        if !document.hasUnautosavedChanges { document.updateChangeCount(.changeDone) }
        document.autosave(withImplicitCancellability: false) { error in
            if let error {
                log.error("Autosave failed: \(error.localizedDescription)")
            } else {
                onSaved()
            }
        }
    }

    private static func document(at fileURL: URL?) -> NSDocument? {
        guard let fileURL else { return nil }
        return NSDocumentController.shared.documents.first { $0.fileURL == fileURL }
    }
}
