import CoreText
import Foundation
import OSLog

nonisolated private let log = Logger(subsystem: "ch.josia.cuedeck", category: "BundledFonts")

/// Registers the bundled Geist fonts for this process, so blocks match the slide design on any Mac
/// without installing the fonts.
enum BundledFonts {
    static func register() {
        let urls =
            (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [])
        let fonts = urls.filter { $0.lastPathComponent.hasPrefix("Geist") }
        guard !fonts.isEmpty else {
            log.error("No bundled Geist fonts found")
            return
        }
        CTFontManagerRegisterFontURLs(fonts as CFArray, .process, true) { errors, _ in
            for error in errors as? [Error] ?? [] {
                log.error("Font registration failed: \(error.localizedDescription)")
            }
            return true
        }
    }
}
