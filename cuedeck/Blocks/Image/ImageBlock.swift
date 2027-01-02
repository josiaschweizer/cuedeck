import AppKit
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct ImageProperties: PropertyGroup {
    var values: PropertyValues

    /// Path inside the file, e.g. "media/<hash>.png".
    var media: String? {
        get { values[property: "media"] }
        set { values[property: "media"] = newValue }
    }
    /// "fill" crops the picture to the frame, "fit" shows all of it.
    var fill: String? {
        get { values[property: "fill"] }
        set { values[property: "fill"] = newValue }
    }
    /// The visible part; nil is the whole picture.
    var crop: ImageCrop? {
        get { values[property: "crop"] }
        set { values[property: "crop"] = newValue }
    }
    /// Corner radius in pixels of the 1920-wide slide.
    var radius: Double? {
        get { values[property: "radius"] }
        set { values[property: "radius"] = newValue }
    }
}

/// Part of a picture in percent of its size.
nonisolated struct ImageCrop: PropertyValue, Equatable {
    var x: Double
    var y: Double
    var w: Double
    var h: Double

    init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    init?(json: JSONValue) {
        guard let values = json.objectValue, let x: Double = values[property: "x"],
            let y: Double = values[property: "y"], let w: Double = values[property: "w"],
            let h: Double = values[property: "h"]
        else { return nil }
        self.init(x: x, y: y, w: w, h: h)
    }

    var json: JSONValue { .object(["x": x.json, "y": y.json, "w": w.json, "h": h.json]) }
}

/// A picture from a file.
struct ImageBlock: BlockDefinition {
    let type = "image"
    let help = "Picture."

    let presets = [
        BlockPreset(
            id: "image", title: "Bild", systemImage: "photo", size: CGSize(width: 800, height: 450),
            group: .media, key: ToolKey(character: "b"), keywords: "Foto Grafik PNG SVG", needsFile: true)
    ]

    let properties: [PropertyDescription] = [
        PropertyDescription(
            "media", nil, .media, help: "Path of a picture that is already in the presentation, from get_presentation."),
        .fill,
        PropertyDescription(
            "crop", nil, .area, help: "Shown part in percent of the picture. Leave out for the whole picture."),
        .radius,
    ]

    let keepsProportions = true
    let fileTypes = ImageFile.types

    func view(for block: Block) -> AnyView { AnyView(ImageBlockView(block: block)) }

    func inspector(_ context: BlockInspectorContext) -> AnyView {
        AnyView(ImageSection(properties: properties, context: context))
    }

    func editMode(for block: Block, _ context: BlockEditContext) -> (any BlockEditMode)? {
        ImageCropMode(blockID: block.id, media: context.editor.document.wrappedValue.assets)
    }

    // MARK: - Files

    func content(ofFile url: URL) -> BlockContent? { ImageFile(url: url).map(content) }

    func contents(of pasteboard: NSPasteboard) -> [BlockContent] { ImageFile.read(from: pasteboard).map(content) }

    func replaceContent(of block: inout Block, with content: BlockContent) {
        block[ImageProperties.self].media = content.block[ImageProperties.self].media
        block[ImageProperties.self].crop = nil
    }

    private func content(of file: ImageFile) -> BlockContent {
        var block = Block(type: type)
        block.frame = BlockFrame(size: file.defaultSize, centeredAt: .zero)
        block[ImageProperties.self].media = file.path
        return BlockContent(block: block, media: [file.path: file.data])
    }

    // MARK: - Presenting, checks and AI apps

    func prepare(_ block: Block, media: [String: Data]) {
        if let path = block[ImageProperties.self].media { MediaImages.prepare(path, media: media) }
    }

    func check(_ block: Block, _ check: inout BlockCheck) {
        guard let data = block[ImageProperties.self].media.flatMap({ check.document.assets[$0] }) else { return }
        guard let size = ImageFile.size(of: data) else {
            check.problem("the picture cannot be read.")
            return
        }
        guard SlideFormat(data) != .svg, size.width > 0, size.height > 0 else { return }
        if ImagePlacement(block, picture: size).picture.width / size.width > 1.5 {
            check.hint("the picture is enlarged a lot and may look blurred.")
        }
    }

    /// Keeps the shape of the visible part.
    func naturalHeight(of block: Block, media: [String: Data]) -> Double? {
        let properties = block[ImageProperties.self]
        guard let size = properties.media.flatMap({ media[$0] }).flatMap(ImageFile.size), size.width > 0 else {
            return nil
        }
        let crop = properties.crop ?? ImageCrop(x: 0, y: 0, w: 100, h: 100)
        guard crop.w > 0 else { return nil }
        let slide = BlockFrame.slideSize
        return block.w * slide.width / slide.height * (size.height * crop.h) / (size.width * crop.w)
    }
}

private struct ImageSection: View {
    let properties: [PropertyDescription]
    let context: BlockInspectorContext

    private var isCropping: Bool { context.selection.mode is ImageCropMode }

    var body: some View {
        Section("Bild") {
            Button("Bild ersetzen …", action: context.onReplaceContent)
            HStack {
                Button(isCropping ? "Fertig" : "Zuschneiden") {
                    context.selection.toggleEditing(context.block, in: context.editing)
                }
                .help("Oder Doppelklick auf das Bild. Griffe ändern den Ausschnitt, Ziehen verschiebt das Bild.")
                Spacer()
                if context.block[ImageProperties.self].crop != nil {
                    Button("Ganzes Bild") {
                        context.change("Bildausschnitt ändern") { values, _ in values["crop"] = nil }
                    }
                }
            }
            PropertyFields(properties: properties, context: context)
        }
    }
}
