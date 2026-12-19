import SwiftUI

/// Source slots of the project: main and fallback sources and the key that switches between them.
struct SourceSettingsView: View {
    let project: ProjectModel
    let editor: ProjectEditor

    var body: some View {
        let assignments = KeyAssignments(global: KeyBindingStore.shared.bindings, project: project)
        Form {
            ForEach(project.sources.keys.sorted(), id: \.self) { id in
                Section(project.slotTitle(id)) {
                    slotRows(id, assignments: assignments)
                }
            }
            Section {
                Button("Quellenplatz hinzufügen", systemImage: "plus") {
                    editor.apply("Quellenplatz hinzufügen") { $0.addSlot() }
                }
            } footer: {
                Text(
                    "Ein Bildschirm-Baustein zeigt einen Quellenplatz. USB ohne Gerätename nimmt das nächste freie "
                        + "iPhone; «Fenster» nimmt ein Fenster, dessen Titel oder App den Text enthält (z. B. AirPlay)."
                )
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func slotRows(_ id: String, assignments: KeyAssignments) -> some View {
        let slot = project.sources[id] ?? SourceSlot(label: "", sources: [])
        HStack {
            CommitTextField(title: "Name", text: slot.label, prompt: id) { label in
                editor.apply("Quellenplatz umbenennen") { $0.sources[id]?.label = label }
            }
            Button("Löschen", systemImage: "trash", role: .destructive) {
                editor.apply("Quellenplatz löschen") { $0.sources[id] = nil }
            }
            .labelStyle(.iconOnly)
            .help("Quellenplatz löschen; Bausteine, die ihn zeigen, melden «Quelle fehlt».")
        }
        ForEach(Array(slot.sources.enumerated()), id: \.offset) { index, source in
            sourceRow(slot: id, index: index, source: source, count: slot.sources.count)
        }
        Button("Ersatzquelle hinzufügen", systemImage: "plus") {
            editor.apply("Quelle hinzufügen") { project in
                let usesWindow = project.sources[id]?.sources.contains { $0.type == "window" } ?? false
                project.sources[id]?.sources.append(
                    usesWindow ? SourceRef(type: "usb") : SourceRef(type: "window", match: "AirPlay"))
            }
        }
        LabeledContent("Quelle wechseln") {
            KeyListEditor(
                keys: slot.switchKeys,
                conflicts: { assignments.conflicts(for: $0, excluding: KeyAssignments.id(for: .switchSource(id))) }
            ) { keys in
                editor.apply("Taste ändern") { $0.sources[id]?.switchKeys = keys }
            }
        }
        Text("ID: \(id)").font(.caption).foregroundStyle(.tertiary)
    }

    private func sourceRow(slot: String, index: Int, source: SourceRef, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(index == 0 ? "Hauptquelle" : "Ersatzquelle").font(.headline)
                Spacer()
                Button("Nach oben", systemImage: "arrow.up") {
                    editSources(slot, "Quellen umordnen") { $0.swapAt(index, index - 1) }
                }
                .labelStyle(.iconOnly)
                .disabled(index == 0)
                .help("Zur Hauptquelle machen")
                Button("Entfernen", systemImage: "minus.circle") {
                    editSources(slot, "Quelle entfernen") { $0.remove(at: index) }
                }
                .labelStyle(.iconOnly)
                .help("Quelle entfernen")
            }
            Picker(
                "Art",
                selection: Binding(
                    get: { source.type },
                    set: { type in
                        editSources(slot, "Quelle ändern") { refs in
                            refs[index] = SourceRef(type: type, match: type == "window" ? "AirPlay" : nil)
                        }
                    })
            ) {
                Text("iPhone über USB").tag("usb")
                Text("Fenster (z. B. AirPlay)").tag("window")
            }
            if source.type != "window" {
                devicePicker(slot: slot, index: index, source: source)
            }
            LabeledContent(source.type == "window" ? "Fenster enthält" : "Gerätename enthält") {
                CommitTextField(
                    title: "Suche", text: source.match ?? "",
                    prompt: source.type == "window" ? "AirPlay" : "beliebiges iPhone"
                ) { match in
                    editSources(slot, "Quelle ändern") { $0[index].match = match.isEmpty ? nil : match }
                }
                .labelsHidden()
            }
        }
        .padding(.vertical, 2)
    }

    /// Pins a specific iPhone to this source. The choice is stored in the project, so it survives replugging and
    /// reopening; "automatic" keeps the old behavior (next free phone).
    private func devicePicker(slot: String, index: Int, source: SourceRef) -> some View {
        let connected = ConnectedIPhones.shared.devices
        let assigned = source.deviceId.flatMap { $0.isEmpty || $0 == "…" ? nil : $0 }
        return Picker(
            "iPhone",
            selection: Binding(
                get: { assigned ?? "" },
                set: { id in
                    let name = connected.first { $0.id == id }?.name
                    editSources(slot, "iPhone zuordnen") { refs in
                        refs[index].deviceId = id.isEmpty ? nil : id
                        refs[index].deviceName = id.isEmpty ? nil : name ?? refs[index].deviceName
                    }
                })
        ) {
            Text("Automatisch (nächstes freies)").tag("")
            ForEach(connected) { device in
                Text(device.name).tag(device.id)
            }
            if let assigned, !connected.contains(where: { $0.id == assigned }) {
                Text("\(source.deviceName ?? "iPhone") (nicht verbunden)").tag(assigned)
            }
        }
    }

    private func editSources(_ slot: String, _ name: String, _ change: (inout [SourceRef]) -> Void) {
        editor.apply(name) { project in
            guard var refs = project.sources[slot]?.sources else { return }
            change(&refs)
            project.sources[slot]?.sources = refs
        }
    }
}
