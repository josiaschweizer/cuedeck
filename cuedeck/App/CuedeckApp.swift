//
//  CuedeckApp.swift
//  cuedeck
//

import SwiftUI

@main
struct CuedeckApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: CuedeckDocument()) { file in
            DocumentView(document: file.$document)
        }
        .commands {
            PresentationCommands()
            LabCommands()
        }

        // Phase 0: Prototypen für iPhone per USB, AirPlay-Fenster und SVG.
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

    var body: some Commands {
        CommandMenu("Präsentation") {
            Button("Präsentieren") { startPresentation?.run() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(startPresentation == nil)
        }
    }
}
