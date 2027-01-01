import Foundation
import OSLog
import Observation
import Supabase
import SwiftUI

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "OnlineSync")

/// Keeps one open document in step with its online presentation. Does nothing for normal files.
@Observable
final class OnlineSync {
    enum State: Equatable {
        case saved
        case saving
        case failed(String)
    }

    private(set) var deckID: UUID?
    private(set) var role = OnlineRole.owner
    private(set) var state = State.saved
    /// While presenting, changes by others wait, so the slides do not change in front of the audience.
    @ObservationIgnored var isPaused = false { didSet { if !isPaused { schedule() } } }

    @ObservationIgnored private var document: Binding<CuedeckDocument>?
    @ObservationIgnored private var undoManager: UndoManager?
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var saving: DocumentSaving?
    @ObservationIgnored private var record: OnlineFiles.SyncRecord?
    @ObservationIgnored private var needsPull = false
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var delay: Task<Void, Never>?
    @ObservationIgnored private var listener: Task<Void, Never>?

    var canEdit: Bool { deckID == nil || role.canEdit }

    /// `syncData` is the record that belongs to a document recovered after a crash.
    func start(
        document: Binding<CuedeckDocument>, fileURL: URL?, undoManager: UndoManager?, saving: DocumentSaving,
        syncData: Data?
    ) {
        self.saving = saving
        self.document = document
        self.undoManager = undoManager
        self.fileURL = fileURL
        let recovered = syncData.flatMap { try? JSONDecoder().decode(OnlineFiles.SyncRecord.self, from: $0) }
        guard deckID == nil, let id = OnlineFiles.deckID(of: fileURL),
            let record = recovered ?? OnlineFiles.record(for: id)
        else { return }
        deckID = id
        self.record = record
        role = record.role
        needsPull = true
        schedule()
        listen(to: id)
    }

    /// Called after every change of the document or its file name.
    func documentChanged(_ document: Binding<CuedeckDocument>, fileURL: URL?, undoManager: UndoManager?) {
        self.document = document
        self.undoManager = undoManager
        self.fileURL = fileURL
        schedule(after: .seconds(1))
    }

    /// Leaves the last changes to the running save; what is not online yet is sent when the deck opens again.
    func stop() {
        listener?.cancel()
        delay?.cancel()
        deckID = nil
    }

    // MARK: - Work

    private func schedule(after duration: Duration = .zero) {
        guard deckID != nil else { return }
        delay?.cancel()
        delay = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.startWorker()
        }
    }

    /// One pass at a time, because saving and loading both move the record's base.
    private func startWorker() {
        guard let deckID, worker == nil else { return }
        worker = Task {
            var retry: Duration?
            do {
                try await push(deckID)
                if needsPull, !isPaused { try await pull(deckID) }
                state = .saved
            } catch {
                log.error("Sync failed: \(String(describing: error))")
                state = .failed(OnlineError.text(for: error))
                if !OnlineError.isForbidden(error) { retry = .seconds(5) }
            }
            worker = nil
            if let retry {
                schedule(after: retry)
            } else if state == .saved, (needsPull && !isPaused) || hasLocalChanges {
                schedule(after: .milliseconds(300))
            }
        }
    }

    private var content: OnlineContent? {
        guard let document, let fileURL, let record else { return nil }
        return OnlineFiles.content(of: document.wrappedValue, fileURL: fileURL, record: record)
    }

    private var hasLocalChanges: Bool {
        guard role.canEdit, let record, let content else { return false }
        return !OnlineChanges(from: record.base, to: content).isEmpty
    }

    private func push(_ deckID: UUID) async throws {
        guard role.canEdit, let sent = content, let record, let document else { return }
        let changes = OnlineChanges(from: record.base, to: sent)
        guard !changes.isEmpty else { return }
        state = .saving
        let revision = try await OnlineDecks().save(
            changes, media: document.wrappedValue.mediaByHash, to: deckID)
        var updated = record
        updated.base = sent
        if changes.name != nil, let fileURL { updated.fileName = fileURL.deletingPathExtension().lastPathComponent }
        // Otherwise somebody else saved in between, and their changes still have to be loaded.
        if revision == record.revision + 1 { updated.revision = revision } else { needsPull = true }
        self.record = updated
        persist(updated)
    }

    private func pull(_ deckID: UUID) async throws {
        needsPull = false
        do {
            let decks = try OnlineDecks()
            let (remote, revision) = try await decks.load(deckID)
            let currentRole = try await decks.role(in: deckID)
            let known = document?.wrappedValue.mediaByHash ?? [:]
            let media = try await decks.loadMedia(of: remote, deckID: deckID, known: known)
            guard self.deckID == deckID, !isPaused, let document, let content, var updated = record else {
                needsPull = true
                return
            }
            // Slides added while loading are not in `known`.
            let all = media.merging(document.wrappedValue.mediaByHash) { first, _ in first }
            let merged = currentRole.canEdit ? content.merging(remote, base: updated.base) : remote
            let isDamaged = document.wrappedValue.project.slides.contains(where: \.isUntouchedDamage)
            if merged != content || isDamaged { apply(merged, media: all, to: document) }
            updated.base = remote
            updated.revision = revision
            updated.role = currentRole
            role = currentRole
            record = updated
            persist(updated)
        } catch {
            needsPull = true
            throw error
        }
    }

    /// Undo restores whole snapshots of the document and would take back other people's work, so the undo history
    /// ends here.
    private func apply(_ content: OnlineContent, media: [String: Data], to document: Binding<CuedeckDocument>) {
        document.wrappedValue = content.applied(to: document.wrappedValue, media: media)
        undoManager?.removeAllActions()
    }

    /// The document goes to disk before its record: after a crash in between, an older document with a newer record
    /// would look as if the user had taken back everybody's changes.
    private func persist(_ record: OnlineFiles.SyncRecord) {
        guard let document, let saving else { return }
        do {
            let data = try JSONEncoder().encode(record)
            saving.documentChanged(document.wrappedValue, fileURL: fileURL)
            saving.keepSyncData(data)
        } catch {
            log.error("Saving the sync record failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Changes by others

    private func listen(to deckID: UUID) {
        guard let client = try? AccountStore.shared.client() else { return }
        listener = Task { [weak self] in
            let channel = client.channel("deck:\(deckID.uuidString.lowercased())")
            let messages = channel.broadcastStream(event: "changed")
            let statuses = channel.statusChange
            let reconnects = Task { [weak self] in
                for await status in statuses where status == .subscribed { self?.requestPull() }
            }
            while !Task.isCancelled {
                do {
                    try await channel.subscribeWithError()
                    break
                } catch {
                    // Usually no internet; saving still works later without live changes.
                    try? await Task.sleep(for: .seconds(10))
                }
            }
            for await message in messages {
                let revision = message["payload"]?.objectValue?["revision"]?.intValue
                self?.requestPull(revision: revision)
            }
            reconnects.cancel()
            await client.removeChannel(channel)
        }
    }

    private func requestPull(revision: Int? = nil) {
        if let revision, let record, revision <= record.revision { return }
        needsPull = true
        // Own saves are announced too, often before their answer arrives; a short wait avoids loading them.
        schedule(after: .milliseconds(300))
    }
}
