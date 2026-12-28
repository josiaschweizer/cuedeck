import Foundation
import Observation
import Supabase

/// The signed-in Supabase account of this Mac. The session is kept in the Keychain.
@Observable
final class AccountStore {
    static let shared = AccountStore()
    static let minimumPasswordLength = 8

    /// nil when signed out.
    private(set) var email: String?
    @ObservationIgnored private let configuredClient: SupabaseClient?

    var isConfigured: Bool { configuredClient != nil }

    private init() {
        guard let url = OnlineConfiguration.supabaseURL, let key = OnlineConfiguration.supabaseKey else {
            configuredClient = nil
            return
        }
        let options = SupabaseClientOptions(auth: .init(emitLocalSessionAsInitialSession: true))
        let client = SupabaseClient(supabaseURL: url, supabaseKey: key, options: options)
        configuredClient = client
        email = client.auth.currentSession?.user.email
        Task { [weak self] in
            for await (_, session) in client.auth.authStateChanges { self?.email = session?.user.email }
        }
    }

    func client() throws -> SupabaseClient {
        guard let configuredClient else { throw OnlineError.notConfigured }
        return configuredClient
    }

    func signIn(email: String, password: String) async throws {
        try await client().auth.signIn(email: email, password: password)
    }

    /// Returns false when the address has to be confirmed by e-mail first.
    func signUp(email: String, password: String) async throws -> Bool {
        let response = try await client().auth.signUp(
            email: email, password: password, redirectTo: OnlineConfiguration.webURL)
        return response.session != nil
    }

    func signOut() async throws {
        try await client().auth.signOut(scope: .local)
    }
}
