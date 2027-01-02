import SwiftUI

/// Block and slide operations of the editor, each one undo step.
struct SlideEditing {
    let editor: ProjectEditor
    let slideIndex: Int

    var slide: Slide? {
        editor.project.slides.indices.contains(slideIndex) ? editor.project.slides[slideIndex] : nil
    }
    var blocks: [Block] { slide?.blocks ?? [] }

    // MARK: - Adding

    /// Where a new block goes, in percent of the slide.
    enum Placement {
        case center(CGPoint)
        /// Drawn with the mouse.
        case corners(CGPoint, CGPoint)
    }

    /// Adds a block of a preset; returns its id.
    func add(_ presetID: String, at placement: Placement = .center(CGPoint(x: 50, y: 50))) -> String? {
        guard slide != nil, let preset = BlockRegistry.preset(presetID) else { return nil }
        var id: String?
        editor.apply("\(preset.title) hinzufügen") { project in
            guard let block = newBlock(presetID, at: placement, in: &project) else { return }
            project.slides[slideIndex].blocks.append(block)
            id = block.id
        }
        return id
    }

    /// The block that `add` would create, to show it while it is drawn.
    func draft(_ presetID: String, at placement: Placement) -> Block? {
        var project = editor.project
        return newBlock(presetID, at: placement, in: &project)
    }

    private func newBlock(_ presetID: String, at placement: Placement, in project: inout ProjectModel) -> Block? {
        guard let slide,
            let definition = BlockRegistry.definitions.first(where: { $0.presets.contains { $0.id == presetID } }),
            let preset = definition.presets.first(where: { $0.id == presetID })
        else { return nil }
        var block = Block(type: definition.type)
        preset.configure(&block, &project)
        switch placement {
        case .center(let center): block.frame = BlockFrame(size: preset.size, centeredAt: center)
        case .corners(let start, let end): definition.place(&block, from: start, to: end)
        }
        if slide.hasLightBackground { definition.adaptToLightBackground(&block) }
        return block
    }

    /// Adds blocks made from files or from another app, each a little further down than the one before.
    func add(_ contents: [BlockContent], at center: CGPoint = CGPoint(x: 50, y: 50)) -> Set<String> {
        guard let slide, let first = contents.first else { return [] }
        let new = contents.enumerated().map { position, content in
            var block = content.block
            let offset = Double(position) * 2
            let size = block.frame.rect(in: BlockFrame.slideSize).size
            block.frame = BlockFrame(size: size, centeredAt: CGPoint(x: center.x + offset, y: center.y + offset))
            if slide.hasLightBackground { BlockRegistry.definition(for: block)?.adaptToLightBackground(&block) }
            return block
        }
        let title = contents.count == 1 ? BlockRegistry.title(of: first.block) : "Bausteine"
        editor.applyToDocument("\(title) hinzufügen") { document in
            for content in contents { document.assets.merge(content.media) { current, _ in current } }
            document.project.slides[slideIndex].blocks += new
        }
        return Set(new.map(\.id))
    }

    /// E.g. another picture in the same frame.
    func replaceContent(of id: String, with content: BlockContent) {
        editor.applyToDocument("\(BlockRegistry.title(of: content.block)) ersetzen") { document in
            guard let index = document.project.slides[slideIndex].blocks.firstIndex(where: { $0.id == id }) else {
                return
            }
            document.assets.merge(content.media) { current, _ in current }
            BlockRegistry.definition(for: content.block)?
                .replaceContent(of: &document.project.slides[slideIndex].blocks[index], with: content)
        }
    }

    /// Ids stay if they are free on this slide, so an element that was copied to another slide is still the same one.
    func paste(_ content: BlockClipboard) -> Set<String> {
        guard slide != nil else { return [] }
        var used = Set(blocks.map(\.id))
        let isCopyHere = content.blocks.contains { used.contains($0.id) }
        var copies: [String: String] = [:]
        let new = content.blocks.map { original in
            var block = original
            if !used.insert(block.id).inserted { block.id = UUID().uuidString }
            if isCopyHere { block.frame = block.frame.shiftedForCopy }
            copies[original.id] = block.id
            return block
        }
        editor.applyToDocument("Einsetzen") { document in
            document.assets.merge(content.media) { current, _ in current }
            document.project.timers.merge(content.timers) { current, _ in current }
            document.project.timerGroups.merge(content.timerGroups) { current, _ in current }
            document.project.sources.merge(content.sources) { current, _ in current }
            document.project.slides[slideIndex].blocks += new
            document.project.slides[slideIndex].addAnimations(content.animations, forCopies: copies)
        }
        return Set(new.map(\.id))
    }

    /// Places the copies 20 slide pixels down and to the right, in front of the originals.
    func duplicate(_ ids: Set<String>) -> Set<String> {
        var idsOfCopies: [String: String] = [:]
        let copies = blocks.filter { ids.contains($0.id) }.map { original in
            var copy = original
            copy.id = UUID().uuidString
            copy.frame = original.frame.shiftedForCopy
            idsOfCopies[original.id] = copy.id
            return copy
        }
        updateSlide("Duplizieren") { slide in
            let last = slide.blocks.lastIndex { ids.contains($0.id) } ?? slide.blocks.count - 1
            slide.blocks.insert(contentsOf: copies, at: last + 1)
            slide.addAnimations(slide.animations, forCopies: idsOfCopies)
        }
        return Set(copies.map(\.id))
    }

    // MARK: - Changing

    func update(_ actionName: String, _ change: (inout [Block]) -> Void) {
        updateSlide(actionName) { change(&$0.blocks) }
    }

    private func updateSlide(_ actionName: String, _ change: (inout Slide) -> Void) {
        editor.apply(actionName) { project in
            guard project.slides.indices.contains(slideIndex) else { return }
            change(&project.slides[slideIndex])
        }
    }

    func update(_ ids: Set<String>, _ actionName: String, _ change: (inout Block) -> Void) {
        update(actionName) { blocks in
            for index in blocks.indices where ids.contains(blocks[index].id) { change(&blocks[index]) }
        }
    }

    /// Takes over the blocks of a finished drag.
    func replace(_ changed: [Block], _ actionName: String) {
        update(actionName) { blocks in
            for block in changed {
                if let index = blocks.firstIndex(where: { $0.id == block.id }) { blocks[index] = block }
            }
        }
    }

    /// Moves by slide pixels, as the arrow keys do.
    func nudge(_ ids: Set<String>, dx: Double, dy: Double) {
        let size = BlockFrame.slideSize
        update(ids, "Verschieben") {
            $0.frame = $0.frame.offsetBy(dx: dx / size.width * 100, dy: dy / size.height * 100)
        }
    }

    func delete(_ ids: Set<String>) {
        update("Löschen") { $0.removeAll { ids.contains($0.id) } }
    }

    func arrange(_ ids: Set<String>, _ arrangement: BlockArrangement) {
        update(arrangement.title) { arrangement.apply(to: &$0, selected: ids) }
    }

    // MARK: - Animations

    var animations: [SlideAnimation] { slide?.animations ?? [] }
    var timeline: SlideTimeline { slide?.timeline ?? SlideTimeline([], blocks: []) }

    /// Adds a step for each block, all starting with the same click; returns the id of the first one.
    func addAnimation(_ preset: AnimationPreset, to ids: Set<String>) -> String? {
        let new = blocks.filter { ids.contains($0.id) }.enumerated().map { position, block in
            var step = preset.step(for: block.id)
            if position > 0 { step.trigger = "withPrevious" }
            return step
        }
        updateSlide("Animation hinzufügen") { $0.animations += new }
        return new.first?.id
    }

    func updateAnimation(_ id: String, _ actionName: String, _ change: (inout SlideAnimation) -> Void) {
        updateSlide(actionName) { slide in
            guard let index = slide.animations.firstIndex(where: { $0.id == id }) else { return }
            change(&slide.animations[index])
        }
    }

    func deleteAnimation(_ id: String) {
        updateSlide("Animation löschen") { slide in slide.removeAnimations { $0.id == id } }
    }

    func moveAnimations(from source: IndexSet, to target: Int) {
        updateSlide("Animation verschieben") { $0.animations.move(fromOffsets: source, toOffset: target) }
    }

    // MARK: - Transitions

    func setTransition(_ transition: SlideTransition?, _ actionName: String) {
        updateSlide(actionName) { $0.transition = transition }
    }

    func applyTransitionToAllSlides() {
        let transition = slide?.transition
        editor.apply("Übergang auf alle Folien anwenden") { project in
            for index in project.slides.indices { project.slides[index].transition = transition }
        }
    }

    func setAdvance(after milliseconds: Double?) {
        updateSlide("Weiter ändern") { $0.advanceAfterMs = milliseconds }
    }

    // MARK: - Slides

    /// Adds an empty slide after the current one, in the same color; returns its position.
    func addSlide() -> Int {
        let position = min(slideIndex + 1, editor.project.slides.count)
        var new = Slide(id: UUID().uuidString)
        new.background = slide?.picture == nil ? slide?.background : nil
        if new.background == nil { new.background = SlideBackground(color: "#000000") }
        editor.apply("Neue Folie") { $0.slides.insert(new, at: position) }
        return position
    }

    func duplicateSlide(at index: Int) -> Int {
        let copy = editor.project.slides[index].duplicate()
        editor.apply("Folie duplizieren") { $0.slides.insert(copy, at: index + 1) }
        return index + 1
    }

    func deleteSlide(at index: Int) {
        editor.apply("Folie löschen") { $0.slides.remove(at: index) }
    }

    func moveSlides(from source: IndexSet, to target: Int) {
        editor.apply("Folie verschieben") { $0.slides.move(fromOffsets: source, toOffset: target) }
    }

    func setBackground(_ color: String) {
        editor.apply("Hintergrund ändern") { project in
            guard project.slides.indices.contains(slideIndex) else { return }
            var background = project.slides[slideIndex].background ?? SlideBackground()
            background.color = color
            project.slides[slideIndex].background = background
        }
    }

    func removePicture() {
        editor.apply("Folienbild entfernen") { $0.slides[slideIndex].picture = nil }
    }

    func setHidden(_ hidden: Bool, slide index: Int) {
        editor.apply(hidden ? "Folie ausblenden" : "Folie einblenden") { project in
            guard project.slides.indices.contains(index) else { return }
            project.slides[index].hidden = hidden
        }
    }
}

extension BlockFrame {
    /// Visibly a second block.
    fileprivate var shiftedForCopy: BlockFrame {
        offsetBy(dx: 20 / Self.slideSize.width * 100, dy: 20 / Self.slideSize.height * 100)
    }
}

extension Slide {
    /// The blocks keep their ids, so that a transition can recognize them on both slides.
    func duplicate() -> Slide {
        var copy = self
        copy.id = UUID().uuidString
        // Only one slide can stand for the one in Figma.
        copy.figmaId = nil
        copy.damagedContent = nil
        return copy
    }

    /// Whether white text would be hard to read. Pictures count as dark, like most slides so far.
    fileprivate var hasLightBackground: Bool {
        guard picture == nil, let hex = background?.color,
            let value = UInt32(hex.dropFirst().prefix(6), radix: 16)
        else { return false }
        let (red, green, blue) = (Double(value >> 16), Double(value >> 8 & 0xFF), Double(value & 0xFF))
        return 0.299 * red + 0.587 * green + 0.114 * blue > 150
    }
}
