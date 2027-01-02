import SwiftUI

/// The animations of the slide in the order they run, and the settings of the selected one.
struct AnimationInspector: View {
    let project: ProjectModel
    let editing: SlideEditing
    let selection: SlideSelection
    let preview: AnimationPreview

    private var steps: [SlideAnimation] { editing.animations }
    private var selected: SlideAnimation? { steps.first { $0.id == selection.step } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Menu("Hinzufügen", systemImage: "plus") {
                    ForEach(AnimationPreset.allCases) { preset in
                        Button(preset.title) { add(preset) }
                    }
                }
                .fixedSize()
                .disabled(selection.ids.isEmpty)
                .help(
                    selection.ids.isEmpty
                        ? "Zuerst einen Baustein auf der Folie wählen" : "Animation für die gewählten Bausteine")
                Spacer()
                Button(
                    preview.isRunning ? "Stoppen" : "Vorschau",
                    systemImage: preview.isRunning ? "stop.fill" : "play.fill"
                ) {
                    if preview.isRunning { preview.stop() } else { play() }
                }
                .disabled(steps.isEmpty)
                .help("Alle Schritte auf der Folie abspielen")
            }
            .padding(10)
            if steps.isEmpty {
                ContentUnavailableView(
                    "Keine Animationen", systemImage: "sparkles",
                    description: Text("Einen Baustein auf der Folie wählen und hier eine Animation hinzufügen.")
                )
                .frame(maxHeight: .infinity)
            } else {
                stepList
                Divider()
                if let selected {
                    AnimationStepForm(
                        step: selected, partCount: block(of: selected).map { BlockRegistry.partCount(of: $0) } ?? 1,
                        editing: editing, onPlay: { preview.play(editing.timeline, only: selected.id) }
                    )
                    // Fresh fields per step, so pending text edits cannot land on the next one.
                    .id(selected.id)
                } else {
                    Text("Einen Schritt wählen, um ihn zu bearbeiten. Ziehen ändert die Reihenfolge.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding()
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
    }

    private var stepList: some View {
        let timeline = editing.timeline
        return List(
            selection: Binding(
                get: { selection.step }, set: { id in selection.select(steps.first { $0.id == id }) })
        ) {
            ForEach(steps) { step in
                row(step, click: timeline.group(of: step.id))
                    .tag(step.id)
            }
            .onMove { editing.moveAnimations(from: $0, to: $1) }
        }
        .onDeleteCommand {
            if let selected { editing.deleteAnimation(selected.id) }
        }
        .frame(minHeight: 120, maxHeight: .infinity)
    }

    private func row(_ step: SlideAnimation, click: Int?) -> some View {
        HStack(spacing: 8) {
            Group {
                switch step.trigger {
                case "withPrevious": Image(systemName: "arrow.turn.down.right").help("Mit vorherigem Schritt")
                case "afterPrevious": Image(systemName: "clock").help("Nach vorherigem Schritt")
                default: Text(click.map(String.init) ?? "–").bold().monospacedDigit().help("Klick")
                }
            }
            .frame(width: 22)
            .foregroundStyle(.purple)
            VStack(alignment: .leading, spacing: 1) {
                Text(name(of: step)).lineLimit(1)
                Text(step.title).font(.caption).foregroundStyle(.secondary)
            }
        }
        .fontWeight(selection.ids.contains(step.element) ? .semibold : .regular)
        .contextMenu {
            Button("Abspielen") { preview.play(editing.timeline, only: step.id) }
            Button("Löschen", role: .destructive) { editing.deleteAnimation(step.id) }
        }
    }

    private func block(of step: SlideAnimation) -> Block? { editing.blocks.first { $0.id == step.element } }

    private func name(of step: SlideAnimation) -> String {
        guard let block = block(of: step) else { return "Baustein fehlt" }
        return BlockRegistry.definition(for: block)?.summary(of: block, in: project) ?? block.type
    }

    private func add(_ preset: AnimationPreset) {
        guard let id = editing.addAnimation(preset, to: selection.ids) else { return }
        if selection.ids.count == 1 { selection.select(editing.animations.first { $0.id == id }) }
    }

    private func play() {
        selection.endEditing()
        preview.play(editing.timeline)
    }
}

/// The settings of one step.
private struct AnimationStepForm: View {
    let step: SlideAnimation
    let partCount: Int
    let editing: SlideEditing
    let onPlay: () -> Void

    var body: some View {
        Form {
            Section(step.title) {
                if !step.effects.isEmpty {
                    picker("Effekt", \.effect, step.effects, "Effekt ändern")
                }
                if step.hasDirection { directionPicker }
                if step.kind == "change" { targetFields }
                if step.kind == "in", partCount > 1 {
                    Toggle(
                        "Zeile für Zeile",
                        isOn: Binding(
                            get: { step.byPart }, set: { isOn in update("Zeile für Zeile") { $0.byPart = isOn } })
                    )
                    .help("Jede Zeile erscheint einzeln")
                }
            }
            Section("Ablauf") {
                picker("Start", \.trigger, SlideAnimation.triggers, "Start ändern")
                secondsField("Dauer", \.durationMs)
                secondsField("Verzögerung", \.delayMs)
                picker("Verlauf", \.curve, SlideAnimation.curves, "Verlauf ändern")
            }
            HStack {
                Button("Abspielen", action: onPlay)
                Spacer()
                Button("Löschen", role: .destructive) { editing.deleteAnimation(step.id) }
            }
        }
        .formStyle(.grouped)
        .frame(maxHeight: .infinity)
    }

    private func update(_ actionName: String, _ change: (inout SlideAnimation) -> Void) {
        editing.updateAnimation(step.id, actionName, change)
    }

    private func picker(
        _ title: String, _ keyPath: WritableKeyPath<SlideAnimation, String>, _ options: [SlideAnimation.Option],
        _ actionName: String
    ) -> some View {
        Picker(
            title,
            selection: Binding(
                get: { step[keyPath: keyPath] }, set: { value in update(actionName) { $0[keyPath: keyPath] = value } })
        ) {
            ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
            if !options.contains(where: { $0.value == step[keyPath: keyPath] }) {
                Text(step[keyPath: keyPath]).tag(step[keyPath: keyPath])
            }
        }
    }

    private var directionPicker: some View {
        Picker(
            step.kind == "out" ? "Nach" : "Von",
            selection: Binding(
                get: { step.direction ?? "left" }, set: { value in update("Richtung ändern") { $0.direction = value } })
        ) {
            ForEach(SlideAnimation.directions, id: \.value) { Text($0.title).tag($0.value) }
        }
    }

    @ViewBuilder
    private var targetFields: some View {
        let slide = BlockFrame.slideSize
        targetField("Nach rechts", "px", slide.width / 100, 0, \.dx)
        targetField("Nach unten", "px", slide.height / 100, 0, \.dy)
        targetField("Grösse", "%", 100, 1, \.scale, minimum: 0)
        targetField("Deckkraft", "%", 100, 1, \.opacity, minimum: 0, maximum: 1)
        Text("Der violette Rahmen auf der Folie zeigt das Ziel und lässt sich ziehen.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func targetField(
        _ title: String, _ unit: String, _ factor: Double, _ standard: Double,
        _ keyPath: WritableKeyPath<AnimationTarget, Double?>, minimum: Double = -.infinity, maximum: Double = .infinity
    ) -> some View {
        NumberField(title, unit, value: ((step.target?[keyPath: keyPath] ?? standard) * factor * 10).rounded() / 10) {
            value in
            update("Ziel ändern") { step in
                var target = step.target ?? AnimationTarget()
                target[keyPath: keyPath] = min(max(value / factor, minimum), maximum)
                step.target = target
            }
        }
    }

    private func secondsField(_ title: String, _ keyPath: WritableKeyPath<SlideAnimation, Double>) -> some View {
        NumberField(title, "s", value: step[keyPath: keyPath] / 1000) { seconds in
            update("\(title) ändern") { $0[keyPath: keyPath] = (min(max(seconds, 0), 60) * 1000).rounded() }
        }
    }
}
