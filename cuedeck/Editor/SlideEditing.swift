import Foundation

/// Block and slide operations of the editor, each one undo step.
struct SlideEditing {
    let editor: ProjectEditor
    let slideIndex: Int

    private var blocks: [Block] {
        editor.project.slides.indices.contains(slideIndex) ? editor.project.slides[slideIndex].blocks : []
    }

    /// Adds a block of a registered type centered on a point in percent; returns its id.
    @discardableResult
    func add(type typeID: String, at center: CGPoint = CGPoint(x: 50, y: 50)) -> String? {
        guard let type = BlockRegistry.type(typeID), editor.project.slides.indices.contains(slideIndex) else {
            return nil
        }
        var newID: String?
        editor.apply("\(type.title) hinzufügen") { project in
            let block = type.makeBlock(centeredAt: center, in: &project)
            project.slides[slideIndex].blocks.append(block)
            newID = block.id
        }
        return newID
    }

    func setFrame(_ id: String, to frame: BlockFrame, actionName: String) {
        editor.updateBlock(id, onSlide: slideIndex, actionName) { $0.frame = frame }
    }

    /// Moves by slide pixels, as the arrow keys do.
    func nudge(_ id: String, dx: Double, dy: Double) {
        let size = BlockFrame.slideSize
        editor.updateBlock(id, onSlide: slideIndex, "Baustein verschieben") {
            $0.frame = $0.frame.offsetBy(dx: dx / size.width * 100, dy: dy / size.height * 100)
        }
    }

    /// Places the copy 20 slide pixels down and to the right, so it is visibly a second block.
    @discardableResult
    func duplicate(_ id: String) -> String? {
        guard let original = blocks.first(where: { $0.id == id }) else { return nil }
        var copy = original
        copy.id = UUID().uuidString
        copy.frame = original.frame.offsetBy(
            dx: 20 / BlockFrame.slideSize.width * 100, dy: 20 / BlockFrame.slideSize.height * 100)
        editor.apply("Baustein duplizieren") { project in
            guard let index = project.slides[slideIndex].blocks.firstIndex(where: { $0.id == id }) else { return }
            project.slides[slideIndex].blocks.insert(copy, at: index + 1)
        }
        return copy.id
    }

    func delete(_ id: String) {
        editor.apply("Baustein löschen") { project in
            guard project.slides.indices.contains(slideIndex) else { return }
            project.slides[slideIndex].blocks.removeAll { $0.id == id }
        }
    }

    func setHidden(_ hidden: Bool, slide index: Int) {
        editor.apply(hidden ? "Folie ausblenden" : "Folie einblenden") { project in
            guard project.slides.indices.contains(index) else { return }
            project.slides[index].hidden = hidden
        }
    }
}
