/// A new animation step as the inspector offers it.
enum AnimationPreset: String, CaseIterable, Identifiable {
    case appear, disappear, change, pulse, dim

    var id: Self { self }

    var title: String {
        switch self {
        case .appear: "Erscheinen"
        case .disappear: "Verschwinden"
        case .change: "Bewegen oder Grösse ändern"
        case .pulse: "Pulsieren"
        case .dim: "Andere abdunkeln"
        }
    }

    var systemImage: String {
        switch self {
        case .appear: "eye"
        case .disappear: "eye.slash"
        case .change: "arrow.up.and.down.and.arrow.left.and.right"
        case .pulse: "waveform.path.ecg"
        case .dim: "circle.lefthalf.filled"
        }
    }

    func step(for element: String) -> SlideAnimation {
        switch self {
        case .appear: return SlideAnimation(element: element)
        case .disappear: return SlideAnimation(element: element, kind: "out")
        case .change:
            var step = SlideAnimation(element: element, kind: "change")
            step.target = AnimationTarget(dx: 10, dy: 0, scale: 1)
            step.durationMs = 600
            return step
        case .pulse:
            var step = SlideAnimation(element: element, kind: "emphasis", effect: "pulse")
            step.durationMs = 600
            return step
        case .dim: return SlideAnimation(element: element, kind: "emphasis", effect: "dim")
        }
    }
}

/// Names of the values of a step. Values of a newer app show as they are.
extension SlideAnimation {
    typealias Option = (value: String, title: String)

    static let directions: [Option] = [
        ("left", "Links"), ("right", "Rechts"), ("top", "Oben"), ("bottom", "Unten"),
    ]
    static let triggers: [Option] = [
        ("click", "Bei Klick"), ("withPrevious", "Mit vorherigem Schritt"),
        ("afterPrevious", "Nach vorherigem Schritt"),
    ]
    static let curves: [Option] = [
        ("linear", "Gleichmässig"), ("easeIn", "Langsam beginnen"), ("easeOut", "Langsam enden"),
        ("easeInOut", "Weich"), ("spring", "Federnd"),
    ]

    /// Empty for a change, which has no choice of effects.
    var effects: [Option] {
        switch kind {
        case "in": [("fade", "Einblenden"), ("move", "Hereinbewegen"), ("scale", "Wachsen"), ("wipe", "Aufdecken")]
        case "out": [("fade", "Ausblenden"), ("move", "Hinausbewegen"), ("scale", "Schrumpfen"), ("wipe", "Zudecken")]
        case "emphasis": [("pulse", "Pulsieren"), ("dim", "Andere abdunkeln")]
        default: []
        }
    }

    var title: String {
        if kind == "change" { return "Bewegen" }
        return effects.first { $0.value == effect }?.title ?? effect
    }

    var hasDirection: Bool { kind != "change" && (effect == "move" || effect == "wipe") }
}
