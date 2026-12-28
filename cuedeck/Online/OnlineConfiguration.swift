import Foundation

/// Address and public key of the Supabase project, and the address of the web version. All three are public.
nonisolated enum OnlineConfiguration {
    static var supabaseURL: URL? { url("SupabaseURL") }
    static var supabaseKey: String? { value("SupabasePublishableKey") }
    /// Shared links open the web version, so people need no app.
    static var webURL: URL? { url("CuedeckWebURL") }

    private static func url(_ key: String) -> URL? { value(key).flatMap(URL.init(string:)) }

    private static func value(_ key: String) -> String? {
        let text = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
        return text.isEmpty ? nil : text
    }
}
