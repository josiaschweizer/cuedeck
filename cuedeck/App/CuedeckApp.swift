import SwiftUI

@main
struct CuedeckApp: App {
    init() {
        BundledFonts.register()
    }

    var body: some Scene {
        DocumentGroup(newDocument: CuedeckDocument()) { file in
            DocumentView(document: file.$document, fileURL: file.fileURL)
        }
        .commands {
            PresentationCommands()
            LabCommands()
        }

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
            Button("Folie ersetzen …") { documentActions?.replaceSlide?() }
                .disabled(documentActions?.replaceSlide == nil)
            Button("Bausteine aus JSON laden …") { documentActions?.importBlocks() }
                .disabled(documentActions == nil)
            Button("Ergebnisse zurücksetzen …") { documentActions?.resetResults() }
                .disabled(documentActions == nil)
        }
    }
}
