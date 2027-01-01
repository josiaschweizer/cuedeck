import Foundation

/// Presentation actions that do not depend on a project. Their keys are stored per Mac (`KeyBindingStore`);
/// keys for a project's groups, timers, source slots and results live in the presentation.
nonisolated enum GlobalAction: String, CaseIterable, Codable {
    case next
    case previous
    case jump
    case end
    case toggleProjector
    case swapScreens

    var title: String {
        switch self {
        case .next: "Weiter"
        case .previous: "Zurück"
        case .jump: "Springen (Nummer, dann diese Taste)"
        case .end: "Beenden (verwirft zuerst eine getippte Nummer)"
        case .toggleProjector: "Beamer schwarz / ausblenden"
        case .swapScreens: "Bildschirme tauschen"
        }
    }

    /// Presenter clickers send arrow keys or Page Up/Down; many have a "blank screen" button that sends B or the
    /// period key, and a start button that sends F5 or Esc.
    var defaultKeys: [String] {
        switch self {
        case .next: ["right", "down", "pagedown", "space"]
        case .previous: ["left", "up", "pageup"]
        case .jump: ["return", "enter"]
        case .end: ["esc"]
        case .toggleProjector: ["b", "."]
        case .swapScreens: ["s"]
        }
    }

    @MainActor var presentationAction: PresentationAction {
        switch self {
        case .next: .next
        case .previous: .previous
        case .jump: .confirm
        case .end: .escape
        case .toggleProjector: .toggleProjector
        case .swapScreens: .swapScreens
        }
    }
}
