import SwiftUI

nonisolated struct ScreenProperties: PropertyGroup {
    var values: PropertyValues

    /// Id of a source slot.
    var source: String? {
        get { values[property: "source"] }
        set { values[property: "source"] = newValue }
    }
    /// "fill" crops the picture to the frame, "fit" shows all of it.
    var fill: String? {
        get { values[property: "fill"] }
        set { values[property: "fill"] = newValue }
    }
    /// Corner radius in pixels of the 1920-wide slide.
    var radius: Double? {
        get { values[property: "radius"] }
        set { values[property: "radius"] = newValue }
    }
    /// Draws a Dynamic Island capsule on top of the live picture.
    var island: Bool? {
        get { values[property: "island"] }
        set { values[property: "island"] = newValue }
    }
    /// "#RRGGBB" behind the picture, visible without a signal and around a "fit" picture.
    var background: String? {
        get { values[property: "background"] }
        set { values[property: "background"] = newValue }
    }
}

/// The live picture of an iPhone or a window.
struct ScreenBlock: BlockDefinition {
    let type = "screen"
    let help = "Live picture of an iPhone or a window."

    let presets = [
        BlockPreset(
            id: "screen", title: "Bildschirm", systemImage: "iphone", size: CGSize(width: 348, height: 748),
            group: .live, keywords: "iPhone Gerät Handy Fenster"
        ) { block, project in
            block[ScreenProperties.self].source = project.firstOrNewSlot()
            block[ScreenProperties.self].fill = "fill"
            block[ScreenProperties.self].radius = 54
            block[ScreenProperties.self].island = true
        }
    ]

    let properties: [PropertyDescription] = [
        PropertyDescription("source", "Quelle", .source, help: "Id of a device."),
        .fill,
        .radius,
        PropertyDescription(
            "island", "Dynamic Island", .toggle, standard: false, help: "Draw a Dynamic Island on top."),
        PropertyDescription(
            "background", "Hintergrund", .color, standard: "#000000", help: "Color behind the picture, #RRGGBB."),
    ]

    let hasDashedOutline = true
    let figmaKinds = ["bildschirm", "screen"]

    func view(for block: Block) -> AnyView { AnyView(ScreenBlockView(block: block)) }

    func summary(of block: Block, in project: ProjectModel) -> String {
        "Bildschirm · \(block[ScreenProperties.self].source.map(project.slotTitle) ?? "keine Quelle")"
    }

    func connect(_ block: inout Block, toFigmaLabel label: String, in project: inout ProjectModel) -> String? {
        guard let number = Int(label), (1...9).contains(number) else { return "needs a device number from 1 to 9" }
        while project.sources.count < number { project.addSlot() }
        block[ScreenProperties.self].source = project.sortedSlotIDs[number - 1]
        return nil
    }
}
