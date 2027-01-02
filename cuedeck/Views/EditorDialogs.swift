import SwiftUI
import UniformTypeIdentifiers

/// File dialog, sheets and questions of a document window.
struct EditorDialogs: ViewModifier {
    let actions: EditorActions

    func body(content: Content) -> some View {
        @Bindable var state = actions.state
        content
            // One for all purposes, because only one file importer per view works.
            .fileImporter(
                isPresented: $state.picksFiles, allowedContentTypes: fileTypes, allowsMultipleSelection: allowsSeveral,
                onCompletion: actions.takeFiles
            )
            .sheet(item: $state.sheet, content: sheet)
            .confirmationDialog("Ergebnisse zurücksetzen?", isPresented: $state.confirmsResultsReset) {
                Button("Zurücksetzen", role: .destructive, action: actions.resetResults)
            } message: {
                Text(
                    "Die gestoppten Zeiten aller Timer werden gelöscht. Ergebnis-Bausteine zeigen danach wieder «?:??»."
                )
            }
    }

    private var fileTypes: [UTType] {
        switch actions.state.filePurpose {
        case .slides: [.svg, .png, .folder]
        case .blocks: [.json]
        case .newContent, .replacedContent: BlockRegistry.fileTypes
        case .slidePicture: [.svg, .png]
        }
    }

    private var allowsSeveral: Bool { [.slides, .newContent].contains(actions.state.filePurpose) }

    @ViewBuilder
    private func sheet(_ sheet: EditorState.Sheet) -> some View {
        switch sheet {
        case .timers:
            settings("Timer und Gruppen") {
                TimerSettingsView(
                    project: actions.project, results: actions.state.results.results, editor: actions.editor)
            }
            .frame(width: 460, height: 560)
        case .devices:
            settings("Geräte der Präsentation") {
                DeviceSlotsView(project: actions.project, editor: actions.editor)
            }
            .frame(width: 420, height: 380)
        case .sharing:
            if let deckID = actions.state.online.deckID { ShareView(deckID: deckID) }
        }
    }

    private func settings(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.headline).padding(.top, 14)
            content()
            Divider()
            HStack {
                Spacer()
                Button("Fertig") { actions.state.sheet = nil }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
    }
}
