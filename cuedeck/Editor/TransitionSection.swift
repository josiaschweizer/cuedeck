import SwiftUI

/// How the slide comes in, and when the presentation goes on by itself.
struct TransitionSection: View {
    let slide: Slide
    let fadeMs: Int
    let editing: SlideEditing
    let preview: TransitionPreview
    /// nil if there is no slide before this one.
    let onPreview: (() -> Void)?

    private var transition: SlideTransition? { slide.transition }

    var body: some View {
        Section("Übergang zu dieser Folie") {
            Picker("Effekt", selection: Binding(get: { transition?.effect }, set: setEffect)) {
                Text("Standard (Überblenden)").tag(String?.none)
                Divider()
                ForEach(SlideTransition.effects, id: \.value) { Text($0.title).tag(Optional($0.value)) }
                if let effect = transition?.effect, !SlideTransition.effects.contains(where: { $0.value == effect }) {
                    Text(effect).tag(Optional(effect))
                }
            }
            if let transition, transition.effect != "none" {
                if transition.hasDirection {
                    picker("Von", transition.direction ?? "right", SlideAnimation.directions, "Richtung ändern") {
                        $0.direction = $1
                    }
                }
                NumberField("Dauer", "s", value: (transition.durationMs ?? Double(fadeMs)) / 1000) { seconds in
                    update("Dauer ändern") { $0.durationMs = (min(max(seconds, 0), 60) * 1000).rounded() }
                }
                picker("Verlauf", transition.curve ?? "easeInOut", SlideAnimation.curves, "Verlauf ändern") {
                    $0.curve = $1
                }
            }
            if transition?.effect == "magic" {
                Text(
                    "Bausteine, die es auf beiden Folien gibt, bewegen sich an ihren neuen Platz. Am einfachsten: die "
                        + "Folie davor duplizieren und die Kopie ändern."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            HStack {
                Button(preview.isRunning ? "Stoppen" : "Vorschau") {
                    if preview.isRunning { preview.stop() } else { onPreview?() }
                }
                .disabled(onPreview == nil)
                .help(onPreview == nil ? "Vor dieser Folie kommt keine andere" : "Den Übergang auf der Folie abspielen")
                Spacer()
                Button("Auf alle Folien anwenden") { editing.applyTransitionToAllSlides() }
                    .help("Jede Folie kommt danach mit diesem Übergang")
            }
        }
        Section("Weiter zur nächsten Folie") {
            Picker(
                "Start",
                selection: Binding(
                    get: { slide.advanceAfterMs != nil },
                    set: { isAutomatic in
                        guard isAutomatic != (slide.advanceAfterMs != nil) else { return }
                        editing.setAdvance(after: isAutomatic ? 3000 : nil)
                    })
            ) {
                Text("Bei Klick").tag(false)
                Text("Automatisch").tag(true)
            }
            if let advance = slide.advanceAfterMs {
                NumberField("Nach", "s", value: advance / 1000) { seconds in
                    editing.setAdvance(after: (min(max(seconds, 0), 3600) * 1000).rounded())
                }
                Text("Zählt ab dem Ende der letzten Animation. Eine Taste geht jederzeit vor.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func setEffect(_ effect: String?) {
        guard effect != transition?.effect else { return }
        guard let effect else { return editing.setTransition(nil, "Übergang ändern") }
        let old = transition
        update("Übergang ändern") { transition in
            transition.effect = effect
            // A duration that was chosen by hand stays.
            if old?.durationMs == old.flatMap({ SlideTransition.standardDurations[$0.effect] }) {
                transition.durationMs = SlideTransition.standardDurations[effect]
            }
        }
    }

    private func update(_ actionName: String, _ change: (inout SlideTransition) -> Void) {
        var new = transition ?? SlideTransition()
        change(&new)
        editing.setTransition(new, actionName)
    }

    private func picker(
        _ title: String, _ value: String, _ options: [SlideAnimation.Option], _ actionName: String,
        _ change: @escaping (inout SlideTransition, String) -> Void
    ) -> some View {
        Picker(
            title, selection: Binding(get: { value }, set: { new in update(actionName) { change(&$0, new) } })
        ) {
            ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
            if !options.contains(where: { $0.value == value }) { Text(value).tag(value) }
        }
    }
}

extension SlideTransition {
    static let effects: [SlideAnimation.Option] = [
        ("none", "Keiner"), ("fade", "Überblenden"), ("push", "Schieben"), ("cover", "Darüberschieben"),
        ("wipe", "Aufdecken"), ("magic", "Zauberbewegen"),
    ]
    /// Milliseconds for effects that need more time than the presentation's cross-fade.
    static let standardDurations = ["push": 500.0, "cover": 500.0, "wipe": 500.0, "magic": 800.0]

    var title: String { Self.effects.first { $0.value == effect }?.title ?? effect }
    var hasDirection: Bool { ["push", "cover", "wipe"].contains(effect) }
}
