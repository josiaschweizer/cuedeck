import SwiftUI

nonisolated struct TimerResultProperties: PropertyGroup {
    static let standardPlaceholder = "?:??"

    var values: PropertyValues

    var timer: String? {
        get { values[property: "timer"] }
        set { values[property: "timer"] = newValue }
    }
    var placeholder: String? {
        get { values[property: "placeholder"] }
        set { values[property: "placeholder"] = newValue }
    }
    var style: TextStyle {
        get { values[property: "style"] ?? TextStyle() }
        set { values[property: "style"] = newValue }
    }
}

/// The time at which a timer was stopped.
struct TimerResultBlock: BlockDefinition {
    let type = "timerResult"
    let help = "Stopped time of a timer."

    let presets = [
        BlockPreset(
            id: "timerResult", title: "Ergebnis", systemImage: "flag.checkered", size: CGSize(width: 400, height: 160),
            group: .live, keywords: "Zeit Timer"
        ) { block, project in
            block[TimerResultProperties.self].timer = project.firstOrNewTimer()
            block[TimerResultProperties.self].placeholder = TimerResultProperties.standardPlaceholder
            block[TimerResultProperties.self].style = TextStyle(
                font: "Geist Mono", weight: "light", letterSpacing: -3, size: 120, color: "#FFFFFF", align: "center")
        }
    ]

    let properties: [PropertyDescription] = [
        .timer,
        PropertyDescription(
            "placeholder", "Platzhalter", .text, standard: .string(TimerResultProperties.standardPlaceholder),
            help: "Text before the timer was stopped."),
        .style("Text", standardSize: nil, standardAlign: "center", hasLines: false),
    ]

    let hasDashedOutline = true
    let figmaKinds = ["ergebnis", "result"]

    func view(for block: Block) -> AnyView { AnyView(TimerResultBlockView(block: block)) }

    func summary(of block: Block, in project: ProjectModel) -> String {
        "Ergebnis · \(block[TimerResultProperties.self].timer.map(project.timerTitle) ?? "kein Timer")"
    }

    func check(_ block: Block, _ check: inout BlockCheck) {
        check.checkTimeFits(block[TimerResultProperties.self].style, in: block)
    }

    func connect(_ block: inout Block, toFigmaLabel label: String, in project: inout ProjectModel) -> String? {
        block[TimerResultProperties.self].timer = project.timer(labeled: label)
        return nil
    }
}
