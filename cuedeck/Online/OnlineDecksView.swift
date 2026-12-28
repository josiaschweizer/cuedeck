import SwiftUI

/// Window with the presentations of the signed-in account: open, upload, join by link and delete.
struct OnlineDecksView: View {
    @Environment(\.openDocument) private var openDocument
    @State private var decks: [OnlineDeckInfo] = []
    @State private var message = ""
    @State private var isBusy = false
    @State private var isUploading = false
    @State private var link = ""
    @State private var deckToRemove: OnlineDeckInfo?

    private var account: AccountStore { .shared }

    var body: some View {
        Group {
            if !account.isConfigured {
                ContentUnavailableView(
                    "Nicht eingerichtet", systemImage: "icloud.slash",
                    description: Text("In dieser Version fehlen die Angaben zu Supabase."))
            } else if let email = account.email {
                deckList(email: email)
            } else {
                SignInView()
            }
        }
        .frame(minWidth: 440, minHeight: 320)
        .task(id: account.email) { await run { try await refresh() } }
    }

    private func deckList(email: String) -> some View {
        VStack(spacing: 0) {
            List(decks) { deck in
                HStack {
                    VStack(alignment: .leading) {
                        Text(deck.name)
                        Text(details(of: deck)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Öffnen") { Task { await run { try await open(deck.id) } } }
                    Button(deck.role == .owner ? "Löschen" : "Entfernen", systemImage: "trash") { deckToRemove = deck }
                        .labelStyle(.iconOnly)
                }
                .padding(.vertical, 2)
            }
            .overlay {
                if decks.isEmpty, !isBusy {
                    ContentUnavailableView("Noch keine Online-Präsentationen", systemImage: "icloud")
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("Geteilten Link einfügen", text: $link).onSubmit(join)
                    Button("Öffnen", action: join).disabled(link.isEmpty)
                }
                HStack {
                    Button("Datei hochladen …") { isUploading = true }
                    Button("Aktualisieren", systemImage: "arrow.clockwise") {
                        Task { await run { try await refresh() } }
                    }
                    .labelStyle(.iconOnly)
                    if isBusy { ProgressView().controlSize(.small) }
                    Spacer()
                    Text(email).foregroundStyle(.secondary).lineLimit(1)
                    Button("Abmelden") { Task { await run { try await account.signOut() } } }
                }
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
            }
            .padding(12)
            .disabled(isBusy)
        }
        .fileImporter(isPresented: $isUploading, allowedContentTypes: [.cuedeck]) { result in
            Task { await run { try await upload(result.get()) } }
        }
        .confirmationDialog(
            removalTitle, isPresented: Binding(get: { deckToRemove != nil }, set: { if !$0 { deckToRemove = nil } }),
            presenting: deckToRemove
        ) { deck in
            Button(deck.role == .owner ? "Löschen" : "Entfernen", role: .destructive) {
                Task { await run { try await remove(deck) } }
            }
        } message: { deck in
            Text(
                deck.role == .owner
                    ? "Die Präsentation wird für alle gelöscht. Das lässt sich nicht rückgängig machen."
                    : "Für die anderen bleibt die Präsentation bestehen. Mit dem Link kommst du wieder dazu.")
        }
    }

    private var removalTitle: String {
        guard let deck = deckToRemove else { return "" }
        return deck.role == .owner ? "«\(deck.name)» online löschen?" : "«\(deck.name)» aus deiner Liste entfernen?"
    }

    private func details(of deck: OnlineDeckInfo) -> String {
        let date = deck.updatedAt.formatted(date: .abbreviated, time: .shortened)
        let role =
            switch deck.role {
            case .owner: ""
            case .edit: " · mit dir geteilt"
            case .view: " · nur ansehen"
            }
        return "\(deck.slideCount) Folien · \(date)\(role)"
    }

    // MARK: - Actions

    private func run(_ action: () async throws -> Void) async {
        isBusy = true
        message = ""
        defer { isBusy = false }
        do {
            try await action()
        } catch is CancellationError {
            return
        } catch {
            message = OnlineError.text(for: error)
        }
    }

    private func refresh() async throws {
        decks = account.email == nil ? [] : try await OnlineDecks().list()
    }

    /// An existing copy opens at once, also without internet; `OnlineSync` then loads what is new.
    private func open(_ deckID: UUID) async throws {
        if let copy = OnlineFiles.localCopy(of: deckID) {
            try await openDocument(at: copy)
            return
        }
        let online = try OnlineDecks()
        let (content, revision) = try await online.load(deckID)
        let pictures = try await online.loadPictures(of: content, deckID: deckID)
        let role = try await online.role(in: deckID)
        try await openDocument(
            at: OnlineFiles.create(deckID, content: content, revision: revision, role: role, pictures: pictures))
    }

    private func join() {
        Task {
            await run {
                // The token is the fragment of the link; a bare token works too.
                let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
                let token = text.split(separator: "#").last.map(String.init) ?? ""
                let deckID = try await OnlineDecks().join(token: token)
                link = ""
                try await refresh()
                try await open(deckID)
            }
        }
    }

    private func upload(_ url: URL) async throws {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer { if isAccessing { url.stopAccessingSecurityScopedResource() } }
        let document = try CuedeckDocument(archive: Data(contentsOf: url))
        let deckID = try await OnlineDecks().create(
            name: url.deletingPathExtension().lastPathComponent, document: document)
        try await refresh()
        try await open(deckID)
    }

    private func remove(_ deck: OnlineDeckInfo) async throws {
        let isOpen = NSDocumentController.shared.documents.contains { OnlineFiles.deckID(of: $0.fileURL) == deck.id }
        guard !isOpen else { throw OnlineError.server("Schliesse zuerst das Fenster von «\(deck.name)».") }
        let online = try OnlineDecks()
        if deck.role == .owner { try await online.remove(deck.id) } else { try await online.leave(deck.id) }
        try OnlineFiles.remove(deck.id)
        try await refresh()
    }
}
