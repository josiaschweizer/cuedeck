import Foundation
import OSLog
import Observation

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "KeyBindingStore")

/// App-wide key bindings, stored in the user defaults of this Mac and exchanged with other Macs as settings.json.
@Observable
final class KeyBindingStore {
    static let shared = KeyBindingStore()

    private static let defaultsKey = "keyBindings"

    private(set) var bindings: KeyBindings

    /// The file written by "Exportieren …". Versioned so a later format can still read older exports.
    nonisolated private struct SettingsFile: Codable {
        var version = 1
        var keyBindings: KeyBindings
    }

    enum ImportError: LocalizedError {
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .unreadable(let reason): "Die Einstellungsdatei lässt sich nicht lesen: \(reason)"
            }
        }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey) {
            do {
                bindings = try JSONDecoder().decode(KeyBindings.self, from: data)
                return
            } catch {
                log.error("Stored key bindings unreadable, using defaults: \(error.localizedDescription)")
            }
        }
        bindings = .defaults
    }

    func setKeys(_ keys: [String], for action: GlobalAction) {
        bindings[action] = keys
        save()
    }

    func resetToDefaults() {
        bindings = .defaults
        save()
    }

    func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(SettingsFile(keyBindings: bindings))
    }

    func importData(_ data: Data) throws {
        do {
            bindings = try JSONDecoder().decode(SettingsFile.self, from: data).keyBindings
        } catch {
            throw ImportError.unreadable(error.localizedDescription)
        }
        save()
    }

    private func save() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(bindings), forKey: Self.defaultsKey)
        } catch {
            log.error("Saving key bindings failed: \(error.localizedDescription)")
        }
    }
}
