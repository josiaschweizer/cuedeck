import SwiftUI

/// Chooses a timer, or adds one.
struct TimerPicker: View {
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
                    set: { timer in
                        context.change("Timer ändern", at: path) { values, _ in values[property: name] = timer }
                    })
            ) {
                Text("Kein Timer").tag(String?.none)
                ForEach(sortedTimers, id: \.self) { id in
                    Text("\(project.groupTitle(project.timers[id]?.group ?? "")) · \(project.timerTitle(id))")
                        .tag(Optional(id))
                }
                if let current, project.timers[current] == nil {
                    Text("«\(current)» fehlt").tag(Optional(current))
                }
            }
            Button("Neu", systemImage: "plus") {
                let group = current.flatMap { project.timers[$0]?.group }
                context.change("Timer hinzufügen", at: path) { values, project in
                    values[property: name] = project.addTimer(group: group)
                }
            }
            .labelStyle(.iconOnly)
            .help("Neuen Timer anlegen und hier verwenden")
        }
    }

    private var sortedTimers: [String] {
        project.timers.keys.sorted {
            let first = (project.timers[$0]?.group ?? "", project.timerTitle($0))
            let second = (project.timers[$1]?.group ?? "", project.timerTitle($1))
            return first < second
        }
    }
}
