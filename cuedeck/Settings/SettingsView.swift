import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings window (⌘,): app-wide presentation keys of this Mac, and the keys of the project in the front window.
struct SettingsView: View {
    @State private var message = ""
    @State private var isError = false

    private var store: KeyBindingStore { .shared }
    private var active: ActiveDocument { .shared }

    var body: some View {
        let assignments = KeyAssignments(global: store.bindings, project: active.project)
        Form {
            Section {
                ForEach(GlobalAction.allCases, id: \.self) { action in
                    LabeledContent(action.title) {
                        KeyListEditor(
                            keys: store.bindings[action],
                            conflicts: { assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: action)) }
                        ) { keys in
                            store.setKeys(keys, for: action)
                        }
                    }
                }
            } header: {
                Text("Präsentation (alle Projekte)")
            } footer: {
                Text(
                    "Wird auf diesem Mac gespeichert. Ziffern tippen immer eine Foliennummer, ausser eine Taste ist "
                        + "hier oder im Projekt anders belegt."
                )
            }

            Section {
                HStack {
                    Button("Standard wiederherstellen") {
                        store.resetToDefaults()
                        show("Standardtasten wiederhergestellt.")
                    }
                    Spacer()
                    Button("Exportieren …", action: exportSettings)
                    Button("Importieren …", action: importSettings)
                }
                if !message.isEmpty {
                    Text(message).foregroundStyle(isError ? .red : .secondary)
                }
            } footer: {
                Text("Export und Import als settings.json, z. B. für den Präsentations-Mac.")
            }

            projectSection(assignments: assignments)
        }
        .formStyle(.grouped)
        .frame(minWidth: 620, idealWidth: 680, minHeight: 520, idealHeight: 720)
    }

    @ViewBuilder
    private func projectSection(assignments: KeyAssignments) -> some View {
        if let project = active.project, let editor = active.editor {
            Section {
                ForEach(Array(KeyRouter.projectKeys(project).enumerated()), id: \.offset) { _, entry in
                    let (action, keys) = entry
                    LabeledContent(KeyAssignments.title(for: action, in: project)) {
                        KeyListEditor(
                            keys: keys,
                            conflicts: { assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: action)) }
                        ) { newKeys in
                            editor.apply("Taste ändern") { KeyAssignments.setKeys(newKeys, for: action, in: &$0) }
                        }
                    }
                }
            } header: {
                Text("Projekt «\(active.title)»")
            } footer: {
                Text(
                    "Diese Tasten gehören zum Projekt und werden in der .cuedeck-Datei gespeichert. Sie haben Vorrang, "
                        + "solange ihre Aktion möglich ist (Stopp z. B. nur, während der Timer läuft); sonst gilt die "
                        + "Belegung oben. Timer, Gruppen und Quellen werden im Dokumentfenster angelegt (Präsentation › Timer und Gruppen)."
                )
            }
        } else {
            Section("Projekt") {
                Text("Kein Projekt geöffnet. Tasten für Timer und Quellen gehören zum jeweiligen Projekt.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func show(_ text: String, error: Bool = false) {
        message = text
        isError = error
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "settings.json"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try store.exportData().write(to: url, options: .atomic)
                show("Tasten nach «\(url.lastPathComponent)» exportiert.")
            } catch {
                show("Export fehlgeschlagen: \(error.localizedDescription)", error: true)
            }
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try store.importData(try Data(contentsOf: url))
                show("Tasten aus «\(url.lastPathComponent)» übernommen.")
            } catch {
                show(error.localizedDescription, error: true)
            }
        }
    }
}
