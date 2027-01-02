import Foundation
import Supabase

nonisolated enum OnlineRole: String, Codable {
    case owner
    case edit
    case view

    var canEdit: Bool { self != .view }
}

nonisolated struct OnlineDeckInfo: Identifiable, Equatable {
    var id: UUID
    var name: String
    var updatedAt: Date
    var slideCount: Int
    var role: OnlineRole
}

nonisolated struct OnlineMember: Decodable, Identifiable {
    var userID: UUID
    var email: String
    var role: OnlineRole
    var id: UUID { userID }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case email
        case role
    }
}

/// Presentations in Supabase (see `supabase/migrations`). The rights are checked by the database.
struct OnlineDecks {
    let client: SupabaseClient

    init() throws { client = try AccountStore.shared.client() }

    private var storage: StorageFileApi { client.storage.from("slides") }

    // Storage policies compare lowercase paths, as Postgres writes UUIDs.
    // The ending is always .svg, whatever the file is: rows and access rules only know the hash.
    private static func path(_ deckID: UUID, _ hash: String) -> String {
        "\(deckID.uuidString.lowercased())/\(hash).svg"
    }

    // MARK: - Reading

    /// Own decks and those shared with the signed-in user.
    func list() async throws -> [OnlineDeckInfo] {
        struct Row: Decodable {
            struct Count: Decodable { var count: Int }
            struct Member: Decodable {
                var userID: UUID
                var role: OnlineRole
            }
            var id: UUID
            var name: String
            var updatedAt: Date
            var ownerID: UUID
            var slides: [Count]
            var members: [Member]
        }
        let userID = try await client.auth.session.user.id
        let rows: [Row] =
            try await client.from("decks")
            .select(
                """
                id, name, updatedAt:updated_at, ownerID:owner_id, slides:deck_slides(count), \
                members:deck_members(userID:user_id, role)
                """
            )
            .order("updated_at", ascending: false)
            .execute().value
        return rows.map { row in
            OnlineDeckInfo(
                id: row.id, name: row.name, updatedAt: row.updatedAt, slideCount: row.slides.first?.count ?? 0,
                role: row.ownerID == userID
                    ? .owner : row.members.first { $0.userID == userID }?.role ?? .view)
        }
    }

    func role(in deckID: UUID) async throws -> OnlineRole {
        try await list().first { $0.id == deckID }?.role ?? .view
    }

    func load(_ deckID: UUID) async throws -> (content: OnlineContent, revision: Int) {
        struct Row: Decodable {
            struct SlideRow: Decodable {
                var id: String
                var position: Int
                var data: Slide
                var hash: String?
            }
            var name: String
            var project: [String: JSONValue]
            var revision: Int
            var slides: [SlideRow]
        }
        // One request, so deck and slides are from the same moment.
        let rows: [Row] =
            try await client.from("decks")
            .select("name, project, revision, slides:deck_slides(id, position, data, hash:svg_hash)")
            .eq("id", value: deckID)
            .execute().value
        guard let row = rows.first else { throw OnlineError.missing }
        let slides = row.slides.sorted { ($0.position, $0.id) < ($1.position, $1.id) }
            .map { OnlineContent.SlideEntry(slide: $0.data, hash: $0.hash) }
        return (
            OnlineContent(name: row.name, project: try ProjectModel(sharedFields: row.project), slides: slides),
            row.revision
        )
    }

    /// Media of the content by hash; those in `known` are not loaded again.
    func loadMedia(
        of content: OnlineContent, deckID: UUID, known: [String: Data] = [:]
    ) async throws -> [String: Data] {
        var result = known
        let missing = content.media.subtracting(known.keys)
        let storage = storage
        try await withThrowingTaskGroup(of: (String, Data).self) { group in
            for hash in missing {
                let path = Self.path(deckID, hash)
                group.addTask { (hash, try await storage.download(path: path)) }
            }
            for try await (hash, data) in group { result[hash] = data }
        }
        return result
    }

    // MARK: - Writing

    /// Saves changed parts and returns the new revision.
    func save(
        _ changes: OnlineChanges, media: [String: Data], to deckID: UUID
    ) async throws -> Int {
        struct SlideRow: Encodable {
            var id: String
            var position: Int
            var data: JSONValue
            /// Null is written too, so that a slide can lose its picture.
            var hash: String?

            enum CodingKeys: String, CodingKey {
                case id
                case position
                case data
                case hash = "svg_hash"
            }

            func encode(to encoder: Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(id, forKey: .id)
                try container.encode(position, forKey: .position)
                try container.encode(data, forKey: .data)
                try container.encode(hash, forKey: .hash)
            }
        }
        struct Parameters: Encodable {
            var deck: UUID
            var name: String?
            var project: [String: JSONValue]
            var slides: [SlideRow]
            var removedSlides: [String]

            enum CodingKeys: String, CodingKey {
                case deck
                case name = "new_name"
                case project = "new_project"
                case slides = "changed_slides"
                case removedSlides = "removed_slides"
            }
        }
        for hash in changes.newMedia {
            guard let data = media[hash] else {
                let position = changes.slides.first { $0.entry.hash == hash }?.position
                throw position.map { OnlineError.missingPicture(slide: $0 + 1) } ?? OnlineError.missingMedia
            }
            try await upload(data, hash: hash, to: deckID)
        }
        let parameters = Parameters(
            deck: deckID, name: changes.name, project: changes.fields,
            slides: try changes.slides.map { change in
                let entry = change.entry
                var data = try JSONValue(encoding: entry.slide).objectValue ?? [:]
                if case .array(let blocks) = data["blocks"] { data["blocks"] = .array(blocks.map(Block.flat)) }
                // The name of this field in rows since the first online version.
                data["file"] = entry.hash.map { .string(OnlineContent.path(for: $0, data: media[$0])) }
                return SlideRow(
                    id: entry.slide.id, position: change.position, data: .object(data), hash: entry.hash)
            },
            removedSlides: changes.removedSlides)
        return try await client.rpc("save_deck", params: parameters).execute().value
    }

    private func upload(_ data: Data, hash: String, to deckID: UUID) async throws {
        do {
            try await storage.upload(
                Self.path(deckID, hash), data: data,
                options: FileOptions(
                    cacheControl: "31536000", contentType: MediaPath.mimeType(of: data) ?? "image/svg+xml"))
        } catch let error as StorageError where error.statusCode == "409" {
            // The same content is already there.
        }
    }

    /// Puts a copy of the document into the account and returns its id.
    func create(name: String, document: CuedeckDocument) async throws -> UUID {
        struct NewDeck: Encodable {
            var id: UUID
            var name: String
        }
        guard document.damagedSlideNumbers.isEmpty else {
            throw OnlineError.damagedSlides(document.damagedSlideNumbers)
        }
        let id = UUID()
        try await client.from("decks").insert(NewDeck(id: id, name: name)).execute()
        do {
            let content = OnlineContent(name: name, document: document)
            let empty = OnlineContent(name: name, project: ProjectModel(), slides: [])
            var changes = OnlineChanges(from: empty, to: content)
            changes.fields = content.project.sharedFields
            changes.newMedia = content.media
            _ = try await save(changes, media: document.mediaByHash, to: id)
        } catch {
            try? await remove(id)
            throw error
        }
        return id
    }

    /// Deletes a deck for everyone. The pictures go first: without the deck nobody has the right to delete them.
    func remove(_ deckID: UUID) async throws {
        let folder = deckID.uuidString.lowercased()
        while true {
            let files = try await storage.list(path: folder, options: SearchOptions(limit: 1000))
            if files.isEmpty { break }
            let removed = try await storage.remove(paths: files.map { "\(folder)/\($0.name)" })
            if removed.isEmpty { break }
        }
        try await client.from("decks").delete().eq("id", value: deckID).execute()
    }

    // MARK: - Sharing

    /// Adds the deck of a shared link to the user's list.
    func join(token: String) async throws -> UUID {
        let id: UUID? = try await client.rpc("join_deck", params: ["link_token": token]).execute().value
        guard let id else { throw OnlineError.invalidLink }
        return id
    }

    func leave(_ deckID: UUID) async throws {
        try await removeMember(client.auth.session.user.id, from: deckID)
    }

    func links(of deckID: UUID) async throws -> [OnlineRole: String] {
        struct Row: Decodable {
            var role: OnlineRole
            var token: String
        }
        let rows: [Row] =
            try await client.from("deck_links").select("role, token").eq("deck_id", value: deckID).execute().value
        return Dictionary(rows.map { ($0.role, $0.token) }, uniquingKeysWith: { first, _ in first })
    }

    func members(of deckID: UUID) async throws -> [OnlineMember] {
        try await client.from("deck_members").select("user_id, email, role").eq("deck_id", value: deckID)
            .order("email").execute().value
    }

    func createLink(_ role: OnlineRole, for deckID: UUID) async throws {
        try await client.from("deck_links").insert(["deck_id": deckID.uuidString, "role": role.rawValue]).execute()
    }

    func removeLink(_ role: OnlineRole, of deckID: UUID) async throws {
        try await client.from("deck_links").delete().eq("deck_id", value: deckID).eq("role", value: role.rawValue)
            .execute()
    }

    func removeMember(_ userID: UUID, from deckID: UUID) async throws {
        try await client.from("deck_members").delete().eq("deck_id", value: deckID).eq("user_id", value: userID)
            .execute()
    }
}
