import SwiftUI

/// Side panel of the editor: the selected block, the project's timers and its source slots.
struct InspectorView: View {
    enum Tab: Hashable {
        case block, timers, sources
    }

    let project: ProjectModel
    let results: [String: Double?]
    let editing: SlideEditing
    let isEditable: Bool
    @Binding var selection: String?
    @Binding var tab: Tab

    var body: some View {
        VStack(spacing: 0) {
            Picker("Bereich", selection: $tab) {
                Text("Baustein").tag(Tab.block)
                Text("Timer").tag(Tab.timers)
                Text("Quellen").tag(Tab.sources)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)
            Divider()
            switch tab {
            case .block: blockTab
            case .timers: TimerSettingsView(project: project, results: results, editor: editing.editor)
            case .sources: SourceSettingsView(project: project, editor: editing.editor)
            }
        }
    }

    private var slideBlocks: [Block] {
        project.slides.indices.contains(editing.slideIndex) ? project.slides[editing.slideIndex].blocks : []
    }

    @ViewBuilder
    private var blockTab: some View {
        if !isEditable {
            ContentUnavailableView(
                "Präsentation läuft", systemImage: "play.rectangle",
                description: Text("Bausteine lassen sich nach dem Präsentieren wieder bearbeiten."))
        } else if let block = slideBlocks.first(where: { $0.id == selection }) {
            BlockInspector(block: block, project: project, editing: editing) { selection = $0 }
                // A fresh inspector per block, so pending text edits cannot land on the next block.
                .id(block.id)
        } else {
            Form {
                Section {
                    if slideBlocks.isEmpty {
                        Text("Diese Folie hat keine Bausteine. Einen aus der Leiste über der Folie hinzufügen.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(slideBlocks) { block in
                        Button {
                            selection = block.id
                        } label: {
                            Label(
                                title(of: block), systemImage: BlockRegistry.type(block.type)?.systemImage ?? "square")
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Bausteine auf dieser Folie")
                } footer: {
                    Text(
                        "Auf der Folie: klicken wählt, ziehen verschiebt, Griffe ändern die Grösse, ⌥ beim Ziehen "
                            + "schaltet das Einrasten aus. Pfeiltasten verschieben um 1 px (⇧ 10 px), ⌘D dupliziert, "
                            + "⌫ löscht."
                    )
                }
            }
            .formStyle(.grouped)
        }
    }

    private func title(of block: Block) -> String {
        let type = BlockRegistry.type(block.type)?.title ?? block.type
        switch block.type {
        case "timer", "timerResult": return "\(type) · \(block.timer.map(project.timerTitle) ?? "kein Timer")"
        case "screen": return "\(type) · \(block.source.map(project.slotTitle) ?? "keine Quelle")"
        default: return type
        }
    }
}
