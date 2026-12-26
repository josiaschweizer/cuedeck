import SwiftUI

/// The project's device numbers. Which phone is behind each number is set app-wide in the device manager.
struct DeviceSlotsView: View {
    let project: ProjectModel
    let editor: ProjectEditor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Form {
            Section {
                ForEach(project.sortedSlotIDs, id: \.self) { id in
                    let number = project.deviceNumber(ofSlot: id) ?? 0
                    HStack {
                        Text("Gerät \(number)").font(.headline)
                        Spacer()
                        Text(DeviceOrderStore.shared.device(number: number)?.name ?? "kein iPhone zugeordnet")
                            .foregroundStyle(.secondary)
                    }
                }
                Button("Gerät hinzufügen", systemImage: "plus") {
                    editor.apply("Gerät hinzufügen") { _ = $0.addSlot() }
                }
                if !project.sources.isEmpty {
                    Button("Letztes Gerät entfernen", systemImage: "minus", role: .destructive) {
                        guard let last = project.sortedSlotIDs.last else { return }
                        editor.apply("Gerät entfernen") { $0.sources[last] = nil }
                    }
                }
            } footer: {
                Text(
                    "Bildschirm-Bausteine zeigen «Gerät 1», «Gerät 2», … Welches iPhone das ist, legst du im Gerätemanager fest."
                )
            }
            Section {
                Button("Gerätemanager öffnen …", systemImage: "iphone.gen3") { openWindow(id: "devices") }
            }
        }
        .formStyle(.grouped)
    }
}
