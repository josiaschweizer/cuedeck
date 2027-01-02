import SwiftUI

/// The line at the bottom of the window: position, messages and hints.
struct EditorStatusBar: View {
    let actions: EditorActions

    private var state: EditorState { actions.state }

    var body: some View {
        HStack {
            Text(actions.slides.isEmpty ? "Keine Folien" : "Folie \(state.index + 1) von \(actions.slides.count)")
                .monospacedDigit()
            if let problem = state.saving.problem {
                Text(problem).foregroundStyle(.red)
            } else if !state.problem.isEmpty {
                Text(state.problem).foregroundStyle(.red)
            } else if !state.message.isEmpty {
                Text(state.message).foregroundStyle(.secondary)
            }
            Spacer()
            onlineStatus
            Text(hint).foregroundStyle(.secondary)
            if state.mode == .design {
                Button(state.showsNotes ? "Notizen ausblenden" : "Notizen", systemImage: "note.text") {
                    state.showsNotes.toggle()
                }
                .buttonStyle(.borderless)
                .help("Sprechernotizen ein- oder ausblenden")
            }
        }
        .lineLimit(1)
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var hint: String {
        if state.tool != nil { return "Auf der Folie zeichnen · ↩ setzt in die Mitte · Esc bricht ab" }
        if !state.selection.ids.isEmpty { return "Pfeiltasten verschieben · Esc hebt Auswahl auf" }
        return "← → blättern"
    }

    @ViewBuilder
    private var onlineStatus: some View {
        if state.online.deckID != nil {
            switch state.online.state {
            case .saved: Text(state.canEdit ? "Online gesichert" : "Nur ansehen").foregroundStyle(.secondary)
            case .saving: Text("Wird online gesichert …").foregroundStyle(.secondary)
            case .failed(let reason): Text("Nicht online gesichert").foregroundStyle(.orange).help(reason)
            }
        }
    }
}
