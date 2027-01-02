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
            EditorMenus()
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
