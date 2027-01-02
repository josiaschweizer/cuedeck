import SwiftUI

/// What is selected and being edited on the current slide.
@Observable
final class SlideSelection {
    var ids: Set<String> = [] {
        didSet {
            if ids != oldValue, let mode, ids != [mode.blockID] { endEditing() }
            if ids != oldValue { step = nil }
        }
    }
    /// The animation step that is being edited in the inspector; its block is selected too.
    private(set) var step: String?
    /// The block that is being edited on the slide, and how.
    private(set) var mode: (any BlockEditMode)?

    /// The selected block, if it is the only one.
    var single: String? { ids.count == 1 ? ids.first : nil }

    /// The edit mode takes the keyboard, e.g. for writing.
    var isTyping: Bool { mode?.replacesBlock == true }

    func select(_ step: SlideAnimation?) {
        if let step { ids = [step.element] }
        self.step = step?.id
    }

    func mode(for id: String) -> (any BlockEditMode)? { mode?.blockID == id ? mode : nil }

    /// A click selects one block; with ⇧ it adds or removes it.
    func click(_ id: String, extends: Bool) {
        if extends { ids.formSymmetricDifference([id]) } else if !ids.contains(id) { ids = [id] }
    }

    /// Selects the block and starts what its type offers on the slide. False if it offers nothing.
    @discardableResult
    func beginEditing(_ block: Block, isNew: Bool = false, in editing: SlideEditing) -> Bool {
        endEditing()
        ids = [block.id]
        guard let slide = editing.slide else { return false }
        let context = BlockEditContext(slideID: slide.id, isNew: isNew, editor: editing.editor)
        mode = BlockRegistry.definition(for: block)?.editMode(for: block, context)
        return mode != nil
    }

    func toggleEditing(_ block: Block, in editing: SlideEditing) {
        if mode(for: block.id) != nil { endEditing() } else { beginEditing(block, in: editing) }
    }

    func endEditing() {
        guard let ended = mode else { return }
        mode = nil
        ended.end()
    }

    /// Forgets blocks that are gone, for example after undo.
    func keep(_ existing: [Block]) {
        let remaining = ids.intersection(existing.map(\.id))
        if remaining != ids { ids = remaining }
    }
}
