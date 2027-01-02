import SwiftUI

/// Chooses a source slot, or adds one.
struct SourcePicker: View {
    let name: String
    let title: String
    let context: BlockInspectorContext
    var path: [String] = []

    private var project: ProjectModel { context.project }
    private var current: String? {
        path.reduce(context.block.properties) { $0[$1]?.objectValue ?? [:] }[property: name]
    }

    var body: some View {
        HStack {
            Picker(
                title,
                selection: Binding(
                    get: { current },
                    set: { source in
                        context.change("Quelle ändern", at: path) { values, _ in values[property: name] = source }
                    })
            ) {
                Text("Keine Quelle").tag(String?.none)
                ForEach(project.sortedSlotIDs, id: \.self) { id in
                    Text(project.slotTitle(id)).tag(Optional(id))
                }
                if let current, project.sources[current] == nil {
                    Text("«\(current)» fehlt").tag(Optional(current))
                }
            }
            Button("Neu", systemImage: "plus") {
                context.change("Gerät hinzufügen", at: path) { values, project in
                    values[property: name] = project.addSlot()
                }
            }
            .labelStyle(.iconOnly)
            .help("Nächste Gerätenummer anlegen und hier verwenden")
        }
    }
}
