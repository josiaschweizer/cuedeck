import Foundation
import OSLog
import SwiftUI

#if canImport(Sparkle)
    import Sparkle
#endif

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "AppUpdater")

/// Sparkle updates from GitHub Releases. Stays inactive until the Sparkle package is added and Info.plist holds a
/// real feed URL and public key, so a half-finished setup never shows update errors during a presentation.
@Observable
final class AppUpdater {
    static let shared = AppUpdater()

    private(set) var isAvailable = false

    #if canImport(Sparkle)
        @ObservationIgnored private let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    #endif

    private init() {
        #if canImport(Sparkle)
            guard Self.isConfigured else {
                log.info("Updates disabled: SUFeedURL or SUPublicEDKey is still a placeholder")
                return
            }
            do {
                try controller.updater.start()
                isAvailable = true
            } catch {
                log.error("Starting the updater failed: \(error.localizedDescription)")
            }
        #endif
    }

    func checkForUpdates() {
        #if canImport(Sparkle)
            controller.checkForUpdates(nil)
        #endif
    }

    private static var isConfigured: Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        let feed = info["SUFeedURL"] as? String ?? ""
        let key = info["SUPublicEDKey"] as? String ?? ""
        return !feed.isEmpty && !feed.contains("OWNER/REPO") && !key.isEmpty && key != "REPLACE_WITH_PUBLIC_KEY"
    }
}

struct UpdateCommands: Commands {
    private let updater = AppUpdater.shared

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Nach Updates suchen …") { updater.checkForUpdates() }
                .disabled(!updater.isAvailable)
        }
    }
}
