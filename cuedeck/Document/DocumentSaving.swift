import AppKit
import Observation
import SwiftUI

/// Keeps one open document safe: every change goes to the working folder at once, the .cuedeck file follows in quiet
/// moments. When the document opens, it looks for changes that a crash left behind.
@Observable
final class DocumentSaving {
    /// Two states of a presentation that both have changes of their own.
    struct Conflict {
        let leftover: WorkingCopyLeftover
        let deck: DeckPackage.Deck
    }

    struct Start {
        /// The state to go on with.
        var document: CuedeckDocument
        /// Of an online presentation, if it is newer than the one next to the file.
        var syncData: Data?
        /// For the status bar.
        var message: String?
    }

    /// Set while the user has to decide.
    private(set) var conflict: Conflict?
    private(set) var problem: String?

    @ObservationIgnored private var workingCopy: WorkingCopy?
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var quiet: Task<Void, Never>?
    @ObservationIgnored private var waitingSince: Date?

    private static let quietTime: TimeInterval = 10
    /// Somebody who works without a break gets the file saved anyway.
    private static let longestWait: TimeInterval = 300

    private struct Weak { weak var saving: DocumentSaving? }
    private static var open: [Weak] = []

    // MARK: - Opening

    /// Starts the working folder, with a newer state from a crash if there is one. The caller puts the returned document
    /// into the window.
    func start(_ opened: CuedeckDocument, fileURL: URL?) -> Start {
        guard workingCopy == nil else { return Start(document: opened) }
        var result = Start(document: opened)
        var finished: [WorkingCopyLeftover] = []
        let hash = opened.workingCopy.sourceHash
        var isDecided = false
        for leftover in WorkingCopyLeftover.all()
        where leftover.belongs(toFile: fileURL, hash: hash, projectId: opened.project.projectId) {
            let outcome = leftover.outcome(hash: hash, opened: opened)
            switch outcome {
            case .unreadable: continue
            case .obsolete:
                // The file is as new, but the online record next to it may not be.
                if !isDecided, leftover.record.known.contains(where: { $0.hash == hash }) {
                    result.syncData = leftover.syncData
                }
                finished.append(leftover)
            case .newer(let deck), .conflict(let deck):
                // Only the newest leftover can go on; an older one is kept as a backup.
                if isDecided {
                    if (try? DeckBackups.keep(opened.replaced(by: deck), as: .workingCopy)) != nil {
                        finished.append(leftover)
                    }
                    continue
                }
                isDecided = true
                if case .conflict = outcome {
                    conflict = Conflict(leftover: leftover, deck: deck)
                } else {
                    result.document = opened.replaced(by: deck)
                    result.syncData = leftover.syncData
                    result.message = "Letzter Stand nach dem unerwarteten Ende wiederhergestellt."
                    finished.append(leftover)
                }
            }
        }
        if result.message == nil, !opened.damagedSlideNumbers.isEmpty {
            result.message = Self.damageMessage(opened.damagedSlideNumbers)
        }
        begin(result.document, opened: opened, fileURL: fileURL, syncData: result.syncData, replacing: finished)
        Self.open.removeAll { $0.saving == nil || $0.saving === self }
        Self.open.append(Weak(saving: self))
        return result
    }

    private func begin(
        _ document: CuedeckDocument, opened: CuedeckDocument, fileURL: URL?, syncData: Data?,
        replacing finished: [WorkingCopyLeftover]
    ) {
        self.fileURL = fileURL
        workingCopy = document.workingCopy
        if opened.isLegacy { keepOriginal(of: opened) }
        document.workingCopy.start(
            document, opened: opened, fileURL: fileURL, syncData: syncData,
            onFailure: { [weak self] reason in
                Task { @MainActor [weak self] in
                    self?.problem = "Die Arbeitskopie lässt sich nicht schreiben: \(reason)"
                }
            },
            // Not before the new folder holds the same.
            onReady: { for leftover in finished { leftover.remove() } })
        scheduleSave()
    }

    /// The old format is gone after the next save, so the file is kept once as it was.
    private func keepOriginal(of document: CuedeckDocument) {
        guard let source = document.workingCopy.source else { return }
        let projectID = document.project.projectId
        Task.detached { try? DeckBackups.keepOriginal(source, projectID: projectID) }
    }

    /// Keeps the chosen state in the window and the other one as a backup.
    func resolve(usingWorkingCopy: Bool, document: Binding<CuedeckDocument>) {
        guard let conflict else { return }
        let mine = document.wrappedValue.replaced(by: conflict.deck)
        do {
            if usingWorkingCopy {
                try DeckBackups.keep(document.wrappedValue, as: .file)
                document.wrappedValue = mine
                documentChanged(mine, fileURL: fileURL)
                workingCopy?.flush()
            } else {
                try DeckBackups.keep(mine, as: .workingCopy)
            }
            conflict.leftover.remove()
            self.conflict = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Leaves the other state where it is, so the question comes again the next time.
    func postponeConflict() { conflict = nil }

    // MARK: - Changes

    /// Called after every change of the document, its results or its file name.
    func documentChanged(_ document: CuedeckDocument, fileURL: URL?) {
        guard let current = workingCopy else { return }
        guard document.workingCopy === current else {
            // "Revert To" reads the file anew.
            current.finish(isDiscarded: true)
            begin(document, opened: document, fileURL: fileURL, syncData: nil, replacing: [])
            return
        }
        if fileURL != self.fileURL {
            self.fileURL = fileURL
            current.fileMoved(to: fileURL)
        }
        current.update(document)
        scheduleSave()
    }

    /// See `WorkingCopy.keepSyncData`.
    func keepSyncData(_ data: Data) {
        workingCopy?.keepSyncData(data)
        scheduleSave()
    }

    private func scheduleSave() {
        let since = waitingSince ?? .now
        waitingSince = since
        let wait = min(Self.quietTime, max(Self.longestWait + since.timeIntervalSinceNow, 0))
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.saveFile()
        }
    }

    private func saveFile() {
        waitingSince = nil
        guard let workingCopy else { return }
        Task {
            if await workingCopy.isFileCurrent() {
                workingCopy.didSave()
            } else {
                DocumentAutosave.save(fileURL) { workingCopy.didSave() }
            }
        }
    }

    // MARK: - Changes while the window is hidden

    // SwiftUI updates hidden windows late, for example while the user is in an AI app or presenting.

    static func documentChanged(_ document: CuedeckDocument) {
        guard let saving = open.lazy.compactMap(\.saving).first(where: { $0.workingCopy === document.workingCopy })
        else { return }
        DocumentAutosave.markChanged(saving.fileURL)
        saving.documentChanged(document, fileURL: saving.fileURL)
    }

    static func resultsChanged(_ fileURL: URL?) {
        guard let fileURL, let saving = open.lazy.compactMap(\.saving).first(where: { $0.fileURL == fileURL }) else {
            return
        }
        saving.workingCopy?.updateResults()
        saving.scheduleSave()
    }

    // MARK: - Closing

    /// The window closed. AppKit has saved the file by then, unless the user did not want that.
    func stop() {
        quiet?.cancel()
        workingCopy?.finish(isDiscarded: DocumentAutosave.hasChanges(fileURL))
        workingCopy = nil
    }

    /// The app quits without closing its windows one by one. A presentation without a file may come back with the next
    /// launch, so its working folder stays.
    static func stopAll() {
        for case let saving? in open.map(\.saving) where saving.fileURL != nil {
            saving.workingCopy?.finish(isDiscarded: false)
            saving.workingCopy = nil
        }
    }

    private static func damageMessage(_ numbers: [Int]) -> String {
        let list = numbers.map(String.init).joined(separator: ", ")
        return numbers.count == 1
            ? "Folie \(list) ist beschädigt. Ihr Inhalt bleibt in der Datei erhalten."
            : "Die Folien \(list) sind beschädigt. Ihr Inhalt bleibt in der Datei erhalten."
    }
}

nonisolated extension CuedeckDocument {
    /// Another state of the same presentation. Files that only the .cuedeck file has are kept.
    func replaced(by deck: DeckPackage.Deck) -> CuedeckDocument {
        var result = self
        result.project = deck.project
        result.assets = deck.assets.merging(assets) { mine, _ in mine }
        return result
    }
}
