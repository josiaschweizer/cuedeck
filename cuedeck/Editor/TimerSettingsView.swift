import SwiftUI

/// Timer groups and timers of the project with their keys.
struct TimerSettingsView: View {
    let project: ProjectModel
    let results: [String: Double?]
    let editor: ProjectEditor

    var body: some View {
        Form { TimerSections(project: project, results: results, editor: editor) }
            .formStyle(.grouped)
    }
}

/// The sections of `TimerSettingsView`, for the inspector of a timer block only its own timer and group.
struct TimerSections: View {
    let project: ProjectModel
    let results: [String: Double?]
    let editor: ProjectEditor
    /// nil shows all timers.
    var only: Set<String>?

    var body: some View {
        let assignments = KeyAssignments(global: KeyBindingStore.shared.bindings, project: project)
        Group {
            Section {
                ForEach(shownGroups, id: \.self) { id in
                    groupRow(id, assignments: assignments)
                }
                if only == nil {
                    Button("Gruppe hinzufügen", systemImage: "plus") {
                        editor.apply("Gruppe hinzufügen") { $0.addGroup() }
                    }
                }
            } header: {
                Text(only == nil ? "Gruppen" : "Gruppe des Timers")
            } footer: {
                Text("Die Start-Taste startet alle Timer der Gruppe, sobald alle auf 0:00 stehen.")
            }

            Section {
                ForEach(sortedTimers, id: \.self) { id in
                    timerRow(id, assignments: assignments)
                }
                if only == nil {
                    Button("Timer hinzufügen", systemImage: "plus") {
                        editor.apply("Timer hinzufügen") { $0.addTimer() }
                    }
                }
            } header: {
                Text("Timer")
            } footer: {
                Text("Die Stopp-Taste stoppt den laufenden Timer; nochmals gedrückt läuft er auf seiner Folie weiter.")
            }

            if only == nil {
                Section("Ergebnisse") {
                    LabeledContent("Zurücksetzen") {
                        KeyListEditor(
                            keys: project.settings.resetResultsKey?.keys ?? [],
                            conflicts: {
                                assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: .resetResults))
                            }
                        ) { keys in
                            editor.apply("Taste ändern") { $0.settings.resetResultsKey = KeyList.optional(keys) }
                        }
                    }
                }
            }
        }
    }

    private var shownGroups: [String] {
        let groups = only.map { Set($0.compactMap { project.timers[$0]?.group }) }
        return project.timerGroups.keys.filter { groups?.contains($0) ?? true }.sorted()
    }

    private var sortedTimers: [String] {
        project.timers.keys.filter { only?.contains($0) ?? true }.sorted {
            (project.timers[$0]?.group ?? "", $0) < (project.timers[$1]?.group ?? "", $1)
        }
    }

    private func groupRow(_ id: String, assignments: KeyAssignments) -> some View {
        let group = project.timerGroups[id] ?? TimerGroup()
        let inUse = project.timers.values.contains { $0.group == id }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                CommitTextField(title: "Name", text: group.label ?? "", prompt: id) { label in
                    editor.apply("Gruppe umbenennen") { $0.timerGroups[id]?.label = label.isEmpty ? nil : label }
                }
                Button("Löschen", systemImage: "trash", role: .destructive) {
                    editor.apply("Gruppe löschen") { $0.timerGroups[id] = nil }
                }
                .labelStyle(.iconOnly)
                .disabled(inUse)
                .help(inUse ? "Die Gruppe enthält noch Timer." : "Gruppe löschen")
            }
            LabeledContent("Start") {
                KeyListEditor(
                    keys: group.startKeys,
                    conflicts: { assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: .startGroup(id))) }
                ) { keys in
                    editor.apply("Taste ändern") { $0.timerGroups[id]?.startKeys = keys }
                }
            }
            LabeledContent("Zurücksetzen") {
                KeyListEditor(
                    keys: group.resetKeys,
                    conflicts: { assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: .resetGroup(id))) }
                ) { keys in
                    editor.apply("Taste ändern") { $0.timerGroups[id]?.resetKeys = keys }
                }
            }
            Text("ID: \(id)").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }

    private func timerRow(_ id: String, assignments: KeyAssignments) -> some View {
        let timer = project.timers[id] ?? TimerDef(label: "", group: "")
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                CommitTextField(title: "Name", text: timer.label, prompt: id) { label in
                    editor.apply("Timer umbenennen") { $0.timers[id]?.label = label }
                }
                Button("Löschen", systemImage: "trash", role: .destructive) {
                    editor.apply("Timer löschen") { $0.removeTimer(id) }
                }
                .labelStyle(.iconOnly)
                .help("Timer löschen; Bausteine, die ihn zeigen, bleiben und zeigen 0:00.")
            }
            Picker(
                "Gruppe",
                selection: Binding(
                    get: { timer.group },
                    set: { group in editor.apply("Gruppe ändern") { $0.timers[id]?.group = group } })
            ) {
                ForEach(project.timerGroups.keys.sorted(), id: \.self) { group in
                    Text(project.groupTitle(group)).tag(group)
                }
                if project.timerGroups[timer.group] == nil {
                    Text("Keine Gruppe").tag(timer.group)
                }
            }
            LabeledContent("Stopp / weiter") {
                KeyListEditor(
                    keys: timer.stopKeys,
                    conflicts: { assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: .toggleTimer(id))) }
                ) { keys in
                    editor.apply("Taste ändern") { $0.timers[id]?.stopKeys = keys }
                }
            }
            Text(resultText(id)).font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }

    private func resultText(_ id: String) -> String {
        let result = (results[id] ?? nil).map { "Ergebnis \(TimerStore.format($0))" } ?? "kein Ergebnis"
        return "ID: \(id) · \(result)"
    }
}
