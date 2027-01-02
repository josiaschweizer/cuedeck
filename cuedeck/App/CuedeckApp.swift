import SwiftUI

@main
enum Main {
    static func main() {
        // Claude and ChatGPT start the same program a second time, without windows (see `AssistantBridge`).
        if CommandLine.arguments.contains(AssistantBridge.argument) { AssistantBridge().run() }
        CuedeckApp.main()
    }
}

struct CuedeckApp: App {
    @NSApplicationDelegateAdaptor private var startWindow: StartWindow

    init() {
        BundledFonts.register()
        _ = AppUpdater.shared
    }

    var body: some Scene {
        DocumentGroup(newDocument: CuedeckDocument()) { file in
            DocumentView(document: file.$document, fileURL: file.fileURL)
        }
        .commands {
            UpdateCommands()
            PresentationCommands()
            BlockCommands()
            LabCommands()
        }

        Window("Cuedeck", id: StartWindow.id) {
            StartView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.presented)

        Settings {
            SettingsView()
        }

        Window("Geräte", id: "devices") {
            DeviceManagerView()
        }
        .defaultSize(width: 520, height: 380)

        Window("Prototyp-Labor", id: "lab") {
            LabView()
        }
        .defaultSize(width: 1100, height: 760)
    }
}

struct LabCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .windowArrangement) {
            Button("Startfenster") { openWindow(id: StartWindow.id) }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Gerätemanager …") { openWindow(id: "devices") }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Prototyp-Labor") { openWindow(id: "lab") }
                .keyboardShortcut("l", modifiers: [.command, .shift])
        }
    }
}

struct PresentationCommands: Commands {
    @FocusedValue(\.startPresentation) private var startPresentation
    @FocusedValue(\.documentActions) private var documentActions

    var body: some Commands {
        CommandMenu("Präsentation") {
            Button("Präsentieren") { startPresentation?.run() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(startPresentation == nil)
            Divider()
            Button("Neue Folie") { documentActions?.addSlide?() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(documentActions?.addSlide == nil)
            Button("Folie duplizieren") { documentActions?.duplicateSlide?() }
                .disabled(documentActions?.duplicateSlide == nil)
            Button("Folie löschen") { documentActions?.deleteSlide?() }
                .disabled(documentActions?.deleteSlide == nil)
            Button(documentActions?.currentSlideHidden == true ? "Folie einblenden" : "Folie ausblenden") {
                documentActions?.toggleSlideHidden?()
            }
            .disabled(documentActions?.toggleSlideHidden == nil)
            Button("Folie ersetzen …") { documentActions?.replaceSlide?() }
                .disabled(documentActions?.replaceSlide == nil)
            Button("Bausteine aus JSON laden …") { documentActions?.importBlocks?() }
                .disabled(documentActions?.importBlocks == nil)
            Button("Ergebnisse zurücksetzen …") { documentActions?.resetResults() }
                .disabled(documentActions == nil)
            Divider()
            Button("Sicherungen zeigen") { DeckBackups.showInFinder() }
        }
    }
}

/// Block commands in the Edit menu. Delete has no menu shortcut: a plain ⌫ there would also fire while typing in
/// a text field; the slide area handles ⌫ itself.
struct BlockCommands: Commands {
    @FocusedValue(\.documentActions) private var documentActions

    var body: some Commands {
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Baustein duplizieren") { documentActions?.duplicateBlocks() }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(count == 0)
            Button("Baustein löschen") { documentActions?.deleteBlocks() }
                .disabled(count == 0)
        }
        CommandMenu("Anordnen") {
            ForEach(BlockArrangement.order) { button($0) }
            Divider()
            ForEach(BlockArrangement.alignment) { button($0) }
            Divider()
            ForEach(BlockArrangement.spacing) { button($0) }
        }
    }

    private var count: Int { documentActions?.selectedCount ?? 0 }

    private func button(_ arrangement: BlockArrangement) -> some View {
        Button(arrangement.title, systemImage: arrangement.systemImage) { documentActions?.arrange(arrangement) }
            .keyboardShortcut(shortcut(for: arrangement))
            .disabled(count < arrangement.minimumCount)
    }

    private func shortcut(for arrangement: BlockArrangement) -> KeyboardShortcut? {
        switch arrangement {
        case .forward: KeyboardShortcut(.upArrow, modifiers: [.command, .option])
        case .backward: KeyboardShortcut(.downArrow, modifiers: [.command, .option])
        case .toFront: KeyboardShortcut(.upArrow, modifiers: [.command, .option, .shift])
        case .toBack: KeyboardShortcut(.downArrow, modifiers: [.command, .option, .shift])
        default: nil
        }
    }
}
