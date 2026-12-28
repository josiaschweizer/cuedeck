import AppKit
import Observation

/// The list of the start window and what can be done with its presentations.
@Observable
final class StartModel {
    private(set) var decks: [RecentDeck] = []
    private(set) var message = ""
    private(set) var isBusy = false

    /// Shows what is on this Mac at once; the account's list follows when the server answers.
    func refresh() async {
        let localFiles = RecentDeck.localFiles()
        guard AccountStore.shared.email != nil else {
            show(localFiles)
            return
        }
        let known = decks.filter(\.isOnline)
        show(localFiles + (known.isEmpty ? RecentDeck.onlineCopies() : known))
        do {
            show(localFiles + (try await OnlineDecks().list().map(RecentDeck.online)))
            message = ""
        } catch is CancellationError {
            return
        } catch {
            show(localFiles + RecentDeck.onlineCopies())
            message = "Online-Liste nicht geladen: \(OnlineError.text(for: error))"
        }
    }

    /// The file to open. An existing copy is used at once, also without internet; `OnlineSync` then loads what is new.
    func file(of deck: RecentDeck) async -> URL? {
        switch deck.place {
        case .local(let url): url
        case .online(let deckID, _): await run { try await Self.copy(of: deckID) }
        }
    }

    /// Adds the presentation of a shared link to the account and returns the file to open.
    func join(link: String) async -> URL? {
        // The token is the fragment of the link; a bare token works too.
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = text.split(separator: "#").last.map(String.init) ?? ""
        return await run { try await Self.copy(of: OnlineDecks().join(token: token)) }
    }

    /// Deletes an own presentation for everyone, or takes a shared one off the list.
    func remove(_ deckID: UUID, name: String, role: OnlineRole) async {
        await run {
            let isOpen = NSDocumentController.shared.documents.contains { OnlineFiles.deckID(of: $0.fileURL) == deckID }
            guard !isOpen else { throw OnlineError.server("Schliesse zuerst das Fenster von «\(name)».") }
            let online = try OnlineDecks()
            if role == .owner { try await online.remove(deckID) } else { try await online.leave(deckID) }
            try OnlineFiles.remove(deckID)
            decks.removeAll { $0.id == deckID.uuidString }
        }
    }

    func signOut() async {
        await run { try await AccountStore.shared.signOut() }
    }

    func report(_ error: any Error) {
        message = OnlineError.text(for: error)
    }

    // MARK: - Helpers

    private func show(_ entries: [RecentDeck]) {
        decks = entries.sorted { $0.date > $1.date }
    }

    @discardableResult
    private func run<T>(_ action: () async throws -> T) async -> T? {
        isBusy = true
        message = ""
        defer { isBusy = false }
        do {
            return try await action()
        } catch {
            report(error)
            return nil
        }
    }

    private static func copy(of deckID: UUID) async throws -> URL {
        if let copy = OnlineFiles.localCopy(of: deckID) { return copy }
        let online = try OnlineDecks()
        let (content, revision) = try await online.load(deckID)
        let pictures = try await online.loadPictures(of: content, deckID: deckID)
        let role = try await online.role(in: deckID)
        return try OnlineFiles.create(deckID, content: content, revision: revision, role: role, pictures: pictures)
    }
}
