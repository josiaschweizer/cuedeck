import SwiftUI

/// First window of the app: new, open, shared link and account on the left, recent presentations on the right.
struct StartView: View {
    private enum Sheet: Identifiable {
        case signIn
        case link

        var id: Self { self }
    }

    @Environment(\.openDocument) private var openDocument
    @Environment(\.newDocument) private var newDocument
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.controlActiveState) private var controlActiveState
    @State private var model = StartModel()
    @State private var selection: RecentDeck.ID?
    @State private var sheet: Sheet?
    @State private var deckToRemove: RecentDeck?

    private var account: AccountStore { .shared }
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        HStack(spacing: 0) {
            actions.frame(width: 300)
            recentDecks.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 460)
        .disabled(model.isBusy)
        .overlay { if model.isBusy { ProgressView() } }
        .onAppear {
            StartWindow.open = { openWindow(id: StartWindow.id) }
            StartWindow.openNew = { newDocument($0) }
        }
        .task(id: account.email) { await model.refresh() }
        .onChange(of: controlActiveState) { _, state in
            if state == .key { Task { await model.refresh() } }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .signIn: SignInSheet()
            case .link: LinkSheet { link in Task { await open(model.join(link: link)) } }
            }
        }
        .confirmationDialog(
            removalTitle, isPresented: Binding(get: { deckToRemove != nil }, set: { if !$0 { deckToRemove = nil } }),
            presenting: deckToRemove
        ) { deck in
            if case .online(let deckID, let role) = deck.place {
                Button(role == .owner ? "Löschen" : "Entfernen", role: .destructive) {
                    Task { await model.remove(deckID, name: deck.name, role: role) }
                }
            }
        } message: { deck in
            Text(
                isOwner(of: deck)
                    ? "Die Präsentation wird für alle gelöscht. Das lässt sich nicht rückgängig machen."
                    : "Für die anderen bleibt die Präsentation bestehen. Mit dem Link kommst du wieder dazu.")
        }
    }

    // MARK: - Left side

    private var actions: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Cuedeck").font(.largeTitle.bold()).padding(.top, 8)
            Text("Version \(version)").foregroundStyle(.secondary)
            Spacer()
            VStack(spacing: 8) {
                StartButton(title: "Neue Präsentation", systemImage: "plus") {
                    newDocument(CuedeckDocument())
                }
                StartButton(title: "Datei öffnen …", systemImage: "folder") {
                    NSDocumentController.shared.openDocument(nil)
                }
                if account.isConfigured {
                    StartButton(title: "Geteilten Link öffnen …", systemImage: "link") { sheet = .link }
                }
            }
            Spacer()
            if account.isConfigured { accountRow }
        }
        .padding(20)
    }

    private var accountRow: some View {
        HStack {
            if let email = account.email {
                Label(email, systemImage: "person.crop.circle").lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Abmelden") { Task { await model.signOut() } }
            } else {
                Text("Nicht angemeldet").foregroundStyle(.secondary)
                Spacer()
                Button("Anmelden …") { sheet = .signIn }
            }
        }
        .font(.callout)
    }

    // MARK: - Right side

    private var recentDecks: some View {
        VStack(spacing: 0) {
            List(model.decks, selection: $selection) { RecentDeckRow(deck: $0) }
                .scrollContentBackground(.hidden)
                .contextMenu(forSelectionType: RecentDeck.ID.self) { ids in
                    if let deck = deck(in: ids) { menu(for: deck) }
                } primaryAction: { ids in
                    if let deck = deck(in: ids) { open(deck) }
                }
                .overlay {
                    if model.decks.isEmpty {
                        ContentUnavailableView("Noch keine Präsentationen", systemImage: "rectangle.on.rectangle")
                    }
                }
            if !model.message.isEmpty {
                Text(model.message)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
        }
        .background(.background.secondary)
    }

    @ViewBuilder
    private func menu(for deck: RecentDeck) -> some View {
        Button("Öffnen") { open(deck) }
        switch deck.place {
        case .local(let url):
            Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        case .online:
            Divider()
            Button(isOwner(of: deck) ? "Online löschen …" : "Aus der Liste entfernen …") { deckToRemove = deck }
        }
    }

    private var removalTitle: String {
        guard let deck = deckToRemove else { return "" }
        return isOwner(of: deck) ? "«\(deck.name)» online löschen?" : "«\(deck.name)» aus deiner Liste entfernen?"
    }

    // MARK: - Actions

    private func deck(in ids: Set<RecentDeck.ID>) -> RecentDeck? {
        model.decks.first { ids.contains($0.id) }
    }

    private func isOwner(of deck: RecentDeck) -> Bool {
        if case .online(_, .owner) = deck.place { true } else { false }
    }

    private func open(_ deck: RecentDeck) {
        Task { await open(model.file(of: deck)) }
    }

    private func open(_ file: URL?) async {
        guard let file else { return }
        do {
            try await openDocument(at: file)
            // A new document window closes this one itself; a document that was open already does not.
            dismissWindow(id: StartWindow.id)
        } catch {
            model.report(error)
        }
    }
}

private struct StartButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage).frame(width: 20)
                Text(title)
                Spacer()
            }
            .padding(.vertical, 4)
        }
        .controlSize(.large)
    }
}

private struct RecentDeckRow: View {
    let deck: RecentDeck

    private var details: String {
        let date = deck.date.formatted(date: .abbreviated, time: .shortened)
        return deck.note.isEmpty ? date : "\(date) · \(deck.note)"
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: deck.isOnline ? "icloud" : "laptopcomputer")
                .font(.title2)
                .foregroundStyle(deck.isOnline ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 30)
                .accessibilityLabel(deck.isOnline ? "Online" : "Auf diesem Mac")
            VStack(alignment: .leading, spacing: 2) {
                Text(deck.name).fontWeight(.medium).lineLimit(1)
                Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
        }
        .padding(.vertical, 5)
    }
}
