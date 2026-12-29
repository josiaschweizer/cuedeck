import SwiftUI

/// A presentation window as seen by tools that work on it from outside.
struct OpenDeck: Identifiable {
    let id: UUID
    var title: String
    var fileURL: URL?
    var document: Binding<CuedeckDocument>
    var undoManager: UndoManager?
    var isPresenting: () -> Bool
    /// False for a presentation that was shared for viewing only.
    var canEdit: () -> Bool
    /// Shows a message in the window's status bar.
    var report: (String) -> Void

    /// Short, because the AI has to repeat it.
    var shortID: String { String(id.uuidString.prefix(8)).lowercased() }
}

final class OpenDecks {
    static let shared = OpenDecks()

    /// The window used last comes first.
    private(set) var decks: [OpenDeck] = []

    private init() {}

    func activate(_ deck: OpenDeck) {
        close(deck.id)
        decks.insert(deck, at: 0)
    }

    func close(_ id: UUID) {
        decks.removeAll { $0.id == id }
    }
}
