import SwiftUI

/// The settings of one animation step.
struct AnimationStepForm: View {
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
