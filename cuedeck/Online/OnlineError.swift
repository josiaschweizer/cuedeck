import Foundation
import Supabase

nonisolated enum OnlineError: LocalizedError {
    case notConfigured
    case missing
    case invalidLink
    case missingPicture(slide: Int)
    case missingMedia
    case damagedSlides([Int])
    /// A message from the server that is already readable.
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Online-Präsentationen sind in dieser Version nicht eingerichtet."
        case .missing: "Diese Präsentation gibt es nicht mehr, oder sie ist nicht mehr mit dir geteilt."
        case .invalidLink: "Dieser Link ist nicht gültig."
        case .missingPicture(let slide): "Das Bild von Folie \(slide) fehlt."
        case .missingMedia: "Ein Bild oder Video der Präsentation fehlt."
        case .damagedSlides(let numbers):
            "Beschädigte Folien lassen sich nicht hochladen: \(numbers.map(String.init).joined(separator: ", "))"
        case .server(let message): message
        }
    }

    /// Supabase errors have English or no descriptions, so the usual ones are translated.
    static func text(for error: any Error) -> String {
        if let error = error as? AuthError {
            switch error.errorCode.rawValue {
            case "invalid_credentials": return "E-Mail oder Passwort stimmt nicht."
            case "email_not_confirmed": return "Bestätige zuerst den Link in der E-Mail."
            case "user_already_exists", "email_exists": return "Zu dieser E-Mail gibt es schon ein Konto."
            case "weak_password": return "Das Passwort ist zu einfach."
            case "email_address_invalid": return "Diese E-Mail-Adresse ist ungültig."
            case "over_email_send_rate_limit", "over_request_rate_limit":
                return "Zu viele Versuche. Versuche es später nochmals."
            default: return error.message
            }
        }
        if let error = error as? PostgrestError {
            // The database has not been prepared for slides without a picture (`supabase/migrations`).
            if error.code == "23502" {
                return "Folien ohne Bild lassen sich noch nicht online sichern. Der Datenbank fehlt eine Anpassung."
            }
            return error.message
        }
        if let error = error as? StorageError {
            return error.statusCode == "415" ? "Diese Art von Bild oder Video ist online nicht erlaubt." : error.message
        }
        if error is URLError { return "Keine Verbindung zum Server." }
        return error.localizedDescription
    }

    /// Trying again does not help when the rights are missing.
    static func isForbidden(_ error: any Error) -> Bool {
        (error as? PostgrestError)?.code == "42501"
    }
}
