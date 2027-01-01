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
nonisolated struct FigmaImport {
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
                    !$0.id.hasPrefix(Self.idPrefix) && $0.type == block.type && $0.timer == block.timer
                        && $0.source == block.source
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
        var block = Block(
            id: Self.idPrefix + layer.id, type: "", x: layer.x / BlockFrame.slideSize.width * 100,
            y: layer.y / BlockFrame.slideSize.height * 100, w: layer.w / BlockFrame.slideSize.width * 100,
            h: layer.h / BlockFrame.slideSize.height * 100)
        switch parts[1].lowercased() {
        case "timer":
            let timer = Self.timer(labeled: parts[2], in: &project)
            block.type = "timer"
            TimerBlockView.configure(&block, in: &project)
            block.timer = timer
            block.style = style(of: layer, default: block.style)
        case "ergebnis", "result":
            let timer = Self.timer(labeled: parts[2], in: &project)
            block.type = "timerResult"
            TimerResultBlockView.configure(&block, in: &project)
            block.timer = timer
            block.style = style(of: layer, default: block.style)
        case "bildschirm", "screen":
            guard let number = Int(parts[2]), (1...9).contains(number) else {
                warnings.append("Slide \(slide): \"\(layer.name)\" needs a device number from 1 to 9.")
                return nil
            }
            while project.sources.count < number { project.addSlot() }
            block.type = "screen"
            ScreenBlockView.configure(&block, in: &project)
            block.source = project.sortedSlotIDs[number - 1]
            block.radius = layer.radius ?? block.radius
        default:
            warnings.append("Slide \(slide): unknown kind \"\(parts[1])\"; use timer, ergebnis or bildschirm.")
            return nil
        }
        return block
    }

    /// Figma decides position and looks; what only Cuedeck knows (placeholder, island, fill …) stays.
    private func merged(_ old: Block, with new: Block, from layer: FigmaSlide.Layer) -> Block {
        var block = old
        block.id = new.id
        block.type = new.type
        block.timer = new.timer
        block.source = new.source
        block.frame = new.frame
        if layer.radius != nil { block.radius = new.radius }
        if layer.text != nil { block.style = style(of: layer, default: old.style) }
        return block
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

    private static func timer(labeled label: String, in project: inout ProjectModel) -> String {
        let known = project.timers.keys.sorted().first {
            $0.lowercased() == label.lowercased() || project.timerTitle($0).lowercased() == label.lowercased()
        }
        if let known { return known }
        let id = project.addTimer()
        project.timers[id]?.label = label
        return id
    }
}
