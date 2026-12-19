//
//  KeyRouter.swift
//  cuedeck
//
//  Zentrale Tastenbelegung für die Präsentation. Später (F19) konfigurierbar,
//  daher als Tabelle statt verstreuter Abfragen.
//

import AppKit

enum PresentationAction: Hashable {
    case next
    case previous
    case digit(Int)
    case confirm
    /// Esc: Nummerneingabe verwerfen, sonst Präsentation beenden.
    case escape
    /// Bei einem Bildschirm: Beamer-Fenster aus-/einblenden. Bei zwei: Beamer schwarz.
    case toggleBeamer
    case swapScreens
}

enum PresentationKey: Hashable {
    case code(UInt16)
    case character(String)
}

struct KeyRouter {
    var bindings: [PresentationKey: PresentationAction]

    static let standard = KeyRouter(bindings: [
        // weiter
        .code(124): .next,      // →
        .code(125): .next,      // ↓
        .code(121): .next,      // Bild↓
        .code(49): .next,       // Leertaste
        // zurück
        .code(123): .previous,  // ←
        .code(126): .previous,  // ↑
        .code(116): .previous,  // Bild↑
        // Sprung
        .code(36): .confirm,    // Return
        .code(76): .confirm,    // Enter (Ziffernblock)
        .code(53): .escape,     // Esc
        .character("b"): .toggleBeamer,
        .character("s"): .swapScreens,
    ])

    /// Liefert die Aktion zu einem Tastendruck oder nil (dann normal weiterreichen, z. B. ⌘Q).
    func action(for event: NSEvent) -> PresentationAction? {
        guard event.type == .keyDown else { return nil }
        let mods = event.modifierFlags.intersection([.command, .control, .option])
        guard mods.isEmpty else { return nil }
        if let action = bindings[.code(event.keyCode)] { return action }
        guard let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty else { return nil }
        if chars.count == 1, let digit = Int(chars) { return .digit(digit) }
        return bindings[.character(chars)]
    }
}
