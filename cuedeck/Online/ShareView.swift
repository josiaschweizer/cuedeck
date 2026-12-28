import AppKit
import SwiftUI

/// Links and people of an online presentation; only the owner sees it.
struct ShareView: View {
    let deckID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var links: [OnlineRole: String] = [:]
    @State private var members: [OnlineMember] = []
    @State private var isLoaded = false
    @State private var copiedRole: OnlineRole?
    @State private var message = ""

    var body: some View {
        VStack(spacing: 0) {
            Form {
                if isLoaded {
                    linkSection(
                        .view, "Ansehen", "Wer den Link hat, kann ansehen, üben und präsentieren, auch ohne Konto.")
                    linkSection(.edit, "Bearbeiten", "Wer den Link hat und angemeldet ist, kann die Folien bearbeiten.")
                    if !members.isEmpty { memberSection }
                } else if message.isEmpty {
                    ProgressView()
                }
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            Button("Fertig") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: 480, height: 420)
        .task { await change {} }
    }

    private func linkSection(_ role: OnlineRole, _ title: String, _ note: String) -> some View {
        Section {
            if let token = links[role] {
                HStack {
                    Button(copiedRole == role ? "Kopiert" : "Link kopieren") { copy(token, role) }
                    Spacer()
                    Button("Ausschalten", role: .destructive) {
                        Task { await change { try await OnlineDecks().removeLink(role, of: deckID) } }
                    }
                }
            } else {
                Button("Link erstellen") {
                    Task { await change { try await OnlineDecks().createLink(role, for: deckID) } }
                }
            }
        } header: {
            Text(title)
        } footer: {
            Text(note)
        }
    }

    private var memberSection: some View {
        Section {
            ForEach(members) { member in
                HStack {
                    Text(member.email).lineLimit(1)
                    Spacer()
                    Text(member.role == .edit ? "Bearbeiten" : "Ansehen").foregroundStyle(.secondary)
                    Button("Entfernen", role: .destructive) {
                        Task { await change { try await OnlineDecks().removeMember(member.userID, from: deckID) } }
                    }
                }
            }
        } header: {
            Text("Personen")
        } footer: {
            Text("Wer hier steht, behält den Zugriff, auch wenn du den Link ausschaltest.")
        }
    }

    private func change(_ action: () async throws -> Void) async {
        message = ""
        do {
            try await action()
            let online = try OnlineDecks()
            links = try await online.links(of: deckID)
            members = try await online.members(of: deckID)
            isLoaded = true
        } catch {
            message = OnlineError.text(for: error)
        }
    }

    private func copy(_ token: String, _ role: OnlineRole) {
        guard let address = OnlineConfiguration.webURL?.appending(path: "shared") else {
            message = "Die Adresse der Web-Version ist in dieser App noch nicht eingetragen."
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("\(address.absoluteString)#\(token)", forType: .string)
        copiedRole = role
    }
}
