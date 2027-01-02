import SwiftUI

/// The commands of a window for the menus. Compared by what the menus show, so that SwiftUI does not rebuild them on
/// every change.
struct EditorCommandSet: Equatable {
    let windowID: UUID
    /// The actions depend on it, e.g. for storing timer results.
    let fileURL: URL?
    let commands: [EditorCommand]
}

extension FocusedValues {
    @Entry var editorCommands: EditorCommandSet?
}

/// The menu bar, built from `EditorCommands`.
struct EditorMenus: Commands {
    @FocusedValue(\.editorCommands) private var focused
    @Environment(\.openWindow) private var openWindow

    private var commands: [EditorCommand] {
        focused?.commands ?? EditorCommands.all(nil, openWindow: openWindow)
    }

    var body: some Commands {
        let commands = commands
        CommandGroup(after: .pasteboard) {
            Divider()
            MenuItems(commands: commands, menu: .edit)
        }
        CommandGroup(before: .toolbar) {
            MenuItems(commands: commands, menu: .view)
            Divider()
        }
        CommandMenu("Einfügen") { MenuItems(commands: commands, menu: .insert) }
        CommandMenu("Anordnen") { MenuItems(commands: commands, menu: .arrange) }
        CommandMenu("Folie") { MenuItems(commands: commands, menu: .slide) }
        CommandMenu("Animation") { MenuItems(commands: commands, menu: .animation) }
        CommandMenu("Präsentation") { MenuItems(commands: commands, menu: .presentation) }
        CommandGroup(after: .windowArrangement) { MenuItems(commands: commands, menu: .window) }
    }
}

private struct MenuItems: View {
    let commands: [EditorCommand]
    let menu: EditorCommand.Menu

    var body: some View {
        let items = commands.filter { $0.menu == menu }
        ForEach(items) { command in
            if let first = items.first(where: { $0.section == command.section }), first.id == command.id,
                command.id != items.first?.id
            {
                Divider()
            }
            item(command)
                .keyboardShortcut(command.shortcut)
                .disabled(!command.isEnabled)
        }
    }

    @ViewBuilder
    private func item(_ command: EditorCommand) -> some View {
        if let isOn = command.isOn {
            Toggle(
                command.title, systemImage: command.systemImage,
                isOn: Binding(get: { isOn }, set: { _ in command.run() }))
        } else {
            Button(command.title, systemImage: command.systemImage, action: command.run)
        }
    }
}
