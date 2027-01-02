import SwiftUI

nonisolated struct TimerProperties: PropertyGroup {
    var values: PropertyValues

    var timer: String? {
        get { values[property: "timer"] }
        set { values[property: "timer"] = newValue }
    }
    var style: TextStyle {
        get { values[property: "style"] ?? TextStyle() }
        set { values[property: "style"] = newValue }
    }
}

/// The running time of a timer.
struct TimerBlock: BlockDefinition {
    let type = "timer"
    let help = "Running time of a timer, 0:00 until it starts."

    let presets = [
        BlockPreset(
            id: "timer", title: "Timer", systemImage: "stopwatch", size: CGSize(width: 400, height: 84),
            group: .live, keywords: "Zeit Uhr Stoppuhr"
        ) { block, project in
            block[TimerProperties.self].timer = project.firstOrNewTimer()
            block[TimerProperties.self].style = TextStyle(
                font: "Geist Mono", weight: "medium", letterSpacing: -2, size: 72, color: "#FFFFFF", align: "center")
        }
    ]

    let properties: [PropertyDescription] = [
        .timer, .style("Text", standardSize: nil, standardAlign: "center", hasLines: false),
    ]

    let hasDashedOutline = true
    let figmaKinds = ["timer"]

    func view(for block: Block) -> AnyView { AnyView(TimerBlockView(block: block)) }

    func summary(of block: Block, in project: ProjectModel) -> String {
        "Timer · \(block[TimerProperties.self].timer.map(project.timerTitle) ?? "kein Timer")"
    }

    func inspector(_ context: BlockInspectorContext) -> AnyView {
        AnyView(
            Group {
                TimerSection(context: context)
                PropertySections(title: "", properties: properties.filter { $0.name == "style" }, context: context)
            })
    }

    func controlledTimers(of block: Block) -> Set<String> {
        Set([block[TimerProperties.self].timer].compactMap { $0 })
    }

    func check(_ block: Block, _ check: inout BlockCheck) {
        check.checkTimeFits(block[TimerProperties.self].style, in: block)
    }

    func connect(_ block: inout Block, toFigmaLabel label: String, in project: inout ProjectModel) -> String? {
        block[TimerProperties.self].timer = project.timer(labeled: label)
        return nil
    }
}

/// The timer with the settings that belong to it and not to the block.
private struct TimerSection: View {
    let context: BlockInspectorContext

    var body: some View {
        Section("Timer") {
            TimerPicker(name: "timer", title: "Timer", context: context)
            if let id = context.block[TimerProperties.self].timer, let timer = context.project.timers[id] {
                Picker(
                    "Gruppe",
                    selection: Binding(
                        get: { timer.group },
                        set: { group in
                            context.change("Gruppe ändern") { _, project in project.timers[id]?.group = group }
                        })
                ) {
                    ForEach(context.project.timerGroups.keys.sorted(), id: \.self) { group in
                        Text(context.project.groupTitle(group)).tag(group)
                    }
                    if context.project.timerGroups[timer.group] == nil {
                        Text("Keine Gruppe").tag(timer.group)
                    }
                }
                LabeledContent("Stopp / weiter") {
                    Text(text(for: timer.stopKeys)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func text(for keys: [String]) -> String {
        keys.isEmpty ? "keine Taste (weiter unten)" : keys.map(PresentationKey.displayName).joined(separator: ", ")
    }
}

// MARK: - Shared with the timer result

extension BlockCheck {
    mutating func checkTimeFits(_ style: TextStyle, in block: Block) {
        checkFont(style)
        guard let size = style.size else { return }
        let font = BlockFont.resolve(family: style.font, weight: style.weight, size: size)
        // Wide enough for times from ten minutes on.
        let text = NSAttributedString(
            string: "00:00", attributes: [.font: font, .kern: size * (style.letterSpacing ?? 0) / 100])
        if text.size().width > block.w / 100 * BlockFrame.slideSize.width + 1 {
            hint("too narrow for times like 10:00, the text would shrink.")
        }
    }
}

extension ProjectModel {
    /// The timer with this id or title, or a new one.
    mutating func timer(labeled label: String) -> String {
        let known = timers.keys.sorted().first {
            $0.lowercased() == label.lowercased() || timerTitle($0).lowercased() == label.lowercased()
        }
        if let known { return known }
        let id = addTimer()
        timers[id]?.label = label
        return id
    }
}
