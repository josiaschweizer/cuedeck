import AppKit

/// A row of the start window: a file on this Mac or a presentation of the account.
struct RecentDeck: Identifiable, Equatable {
    enum Place: Equatable {
        case local(URL)
        case online(UUID, OnlineRole)
    }

    var place: Place
    var name: String
    var date: Date
    /// Follows the date, e.g. "nur ansehen".
    var note = ""

    var id: String {
        switch place {
        case .local(let url): url.absoluteString
        case .online(let deckID, _): deckID.uuidString
        }
    }

    var isOnline: Bool {
        if case .online = place { true } else { false }
    }

    /// Recently opened files. Copies of online presentations are left out, because they are listed as online.
    static func localFiles() -> [RecentDeck] {
        NSDocumentController.shared.recentDocumentURLs.compactMap { url in
            guard OnlineFiles.deckID(of: url) == nil, let date = modificationDate(of: url) else { return nil }
            return RecentDeck(
                place: .local(url), name: url.deletingPathExtension().lastPathComponent, date: date,
                note: (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
        }
    }

    /// Online presentations that were opened on this Mac before; they work without internet.
    static func onlineCopies() -> [RecentDeck] {
        OnlineFiles.deckIDs().compactMap { deckID in
            guard let record = OnlineFiles.record(for: deckID), let url = OnlineFiles.localCopy(of: deckID) else {
                return nil
            }
            return RecentDeck(
                place: .online(deckID, record.role), name: record.base.name,
                date: modificationDate(of: url) ?? .distantPast,
                note: note(for: record.role))
        }
    }

    static func online(_ deck: OnlineDeckInfo) -> RecentDeck {
        RecentDeck(
            place: .online(deck.id, deck.role), name: deck.name, date: deck.updatedAt, note: note(for: deck.role))
    }

    private static func note(for role: OnlineRole) -> String {
        switch role {
        case .owner: ""
        case .edit: "mit dir geteilt"
        case .view: "nur ansehen"
        }
    }

    private static func modificationDate(of url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}
