import SwiftUI

/// Something the user can do in the editor. Menus, the floating bar and the search all show the same list, see
/// `EditorCommands`.
struct EditorCommand: Identifiable {
    /// The menu a command is in. Commands of one menu with different `section`s are separated by a line.
    enum Menu {
        case insert, edit, arrange, slide, animation, presentation, view, window
    }

    let id: String
    let title: String
    let systemImage: String
    let menu: Menu
    var section = 0
    /// Other words that the search finds it by.
    var keywords = ""
    var shortcut: KeyboardShortcut?
    /// Works while the slide has the keyboard focus, without ⌘.
    var key: ToolKey?
    var isEnabled = true
    /// For commands that switch something on and off.
    var isOn: Bool?
    let run: () -> Void

    /// What the search and tooltips show, e.g. "⇧⌘N" or "T".
    var shortcutText: String? { shortcut?.text ?? key?.text }
}

extension EditorCommand: Equatable {
    /// Without the actions, so that menus are only built again when they look different.
    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && a.title == b.title && a.isEnabled == b.isEnabled && a.isOn == b.isOn
    }
}

/// A single key that picks a tool.
struct ToolKey: Equatable {
    let character: Character
    var withShift = false

    var text: String { (withShift ? "⇧" : "") + character.uppercased() }

    func matches(_ press: KeyPress) -> Bool {
        press.modifiers.subtracting(.capsLock) == (withShift ? .shift : [])
            && press.characters.lowercased() == String(character)
    }
}

extension KeyboardShortcut {
    /// As menus show it.
    var text: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        switch key {
        case .return: text += "↩"
        case .upArrow: text += "↑"
        case .downArrow: text += "↓"
        default: text += key.character.uppercased()
        }
        return text
    }
}
