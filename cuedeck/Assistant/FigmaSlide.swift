import Foundation

/// A slide as the script in `guide.txt` reads it from Figma Slides.
nonisolated struct FigmaSlide: Decodable {
    struct Layer: Decodable {
        var id: String
        /// "cuedeck/<kind>/<label>".
        var name: String
        /// Slide pixels.
        var x: Double
        var y: Double
        var w: Double
        var h: Double
        var radius: Double?
        var text: Text?
    }

    struct Text: Decodable {
        var font: String?
        /// Figma's style name, e.g. "Semi Bold".
        var weight: String?
        var size: Double?
        var letterSpacing: Double?
        var color: String?
        var align: String?
    }

    var id: String
    var number: Int
    var notes: String?
    var skipped: Bool?
    var layers: [Layer]?
}

/// Turns named Figma layers into blocks. The rules are described for people and AIs in `guide.txt`.
struct FigmaImport {
    private static let idPrefix = "figma-"
    private(set) var warnings: [String] = []
    private(set) var blockCount = 0

    mutating func apply(_ slides: [FigmaSlide], to project: inout ProjectModel) throws {
        for source in slides {
            let index = project.slides.firstIndex { $0.figmaId == source.id } ?? source.number - 1
            guard project.slides.indices.contains(index),
                project.slides[index].figmaId == nil || project.slides[index].figmaId == source.id
            else {
                throw AssistantError(
                    "Figma slide \(source.number) (\(source.id)) is not in the presentation. Import the pictures first, "
                        + "with figmaIds.")
            }
            project.slides[index].figmaId = source.id
            if let notes = source.notes { project.slides[index].notes = notes }
            if let skipped = source.skipped { project.slides[index].hidden = skipped }
            if let layers = source.layers { apply(layers, toSlide: index, in: &project) }
        }
    }

    private mutating func apply(_ layers: [FigmaSlide.Layer], toSlide index: Int, in project: inout ProjectModel) {
        var blocks = project.slides[index].blocks
        var kept: Set<String> = []
        for layer in layers {
            guard var block = block(for: layer, slide: index + 1, in: &project) else { continue }
            // Also takes over a block placed by hand for the same timer or device, instead of adding a second one.
            let position =
                blocks.firstIndex { $0.id == block.id }
                ?? blocks.firstIndex {
                    !$0.id.hasPrefix(Self.idPrefix) && $0.type == block.type
                        && BlockRegistry.timers(of: $0) == BlockRegistry.timers(of: block)
                        && BlockRegistry.sources(of: $0) == BlockRegistry.sources(of: block)
                }
            kept.insert(block.id)
            blockCount += 1
            if let position {
                let oldID = blocks[position].id
                block = merged(blocks[position], with: block, from: layer)
                for step in project.slides[index].animations.indices
                where project.slides[index].animations[step].element == oldID {
                    project.slides[index].animations[step].element = block.id
                }
                blocks[position] = block
            } else {
                blocks.append(block)
            }
        }
        blocks.removeAll { $0.id.hasPrefix(Self.idPrefix) && !kept.contains($0.id) }
        project.slides[index].blocks = blocks
    }

    private mutating func block(
        for layer: FigmaSlide.Layer, slide: Int, in project: inout ProjectModel
    ) -> Block? {
        let parts = layer.name.split(separator: "/", maxSplits: 2).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3, parts[0].lowercased() == "cuedeck", !parts[2].isEmpty else {
            warnings.append("Slide \(slide): layer \"\(layer.name)\" is not named cuedeck/<kind>/<label>.")
            return nil
        }
        guard
            let definition = BlockRegistry.definitions.first(where: { $0.figmaKinds.contains(parts[1].lowercased()) })
        else {
            let kinds = BlockRegistry.definitions.compactMap(\.figmaKinds.first).joined(separator: ", ")
            warnings.append("Slide \(slide): unknown kind \"\(parts[1])\"; use one of \(kinds).")
            return nil
        }
        var block = Block(
            id: Self.idPrefix + layer.id, type: definition.type, x: layer.x / BlockFrame.slideSize.width * 100,
            y: layer.y / BlockFrame.slideSize.height * 100, w: layer.w / BlockFrame.slideSize.width * 100,
            h: layer.h / BlockFrame.slideSize.height * 100)
        definition.presets[0].configure(&block, &project)
        if let problem = definition.connect(&block, toFigmaLabel: parts[2], in: &project) {
            warnings.append("Slide \(slide): \"\(layer.name)\" \(problem).")
            return nil
        }
        takeLooks(from: layer, for: &block, default: block)
        return block
    }

    /// Figma decides position and looks; what only Cuedeck knows (placeholder, island, fill …) stays.
    private func merged(_ old: Block, with new: Block, from layer: FigmaSlide.Layer) -> Block {
        var block = old
        block.id = new.id
        block.type = new.type
        block.frame = new.frame
        for property in BlockRegistry.definition(for: new)?.properties ?? [] {
            switch property.kind {
            case .timer, .source: block.properties[property.name] = new.properties[property.name]
            default: break
            }
        }
        takeLooks(from: layer, for: &block, default: old)
        return block
    }

    /// Corner radius and text style, for types that have them.
    private func takeLooks(from layer: FigmaSlide.Layer, for block: inout Block, default old: Block) {
        let names = BlockRegistry.definition(for: block)?.properties.map(\.name) ?? []
        if let radius = layer.radius, names.contains("radius") { block.properties[property: "radius"] = radius }
        if layer.text != nil, names.contains("style") {
            block.properties[property: "style"] = style(of: layer, default: old.properties[property: "style"])
        }
    }

    private func style(of layer: FigmaSlide.Layer, default fallback: TextStyle?) -> TextStyle? {
        guard let text = layer.text else { return fallback }
        var style = fallback ?? TextStyle()
        style.font = text.font ?? style.font
        style.size = text.size ?? style.size
        style.letterSpacing = text.letterSpacing ?? style.letterSpacing
        style.color = text.color ?? style.color
        if let weight = text.weight?.lowercased().filter(\.isLetter), BlockFont.weights.contains(weight) {
            style.weight = weight
        }
        if let align = text.align?.lowercased(), ["left", "center", "right"].contains(align) { style.align = align }
        return style
    }
}
