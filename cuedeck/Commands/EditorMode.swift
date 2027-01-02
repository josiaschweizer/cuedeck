import SwiftUI

/// How much of the editor is shown. A mode only changes the view, never the presentation.
enum EditorMode: String, CaseIterable, Identifiable {
    case simple, design, animation

    var id: Self { self }

    var title: String {
        switch self {
        case .simple: "Einfach"
        case .design: "Design"
        case .animation: "Animation"
        }
    }

    var help: String {
        switch self {
        case .simple: "Folie und Notizen, sonst nichts"
        case .design: "Alle Werkzeuge zum Gestalten"
        case .animation: "Schritte und Übergänge"
        }
    }

    var systemImage: String {
        switch self {
        case .simple: "text.below.photo"
        case .design: "paintbrush.pointed"
        case .animation: "wand.and.rays"
        }
    }

    var shortcut: KeyboardShortcut {
        switch self {
        case .simple: KeyboardShortcut("1")
        case .design: KeyboardShortcut("2")
        case .animation: KeyboardShortcut("3")
        }
    }

    var hasInspector: Bool { self != .simple }

    private static let storageKey = "editorMode"

    /// The mode used last on this Mac.
    static var stored: EditorMode {
        get { UserDefaults.standard.string(forKey: storageKey).flatMap(EditorMode.init) ?? .design }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}
