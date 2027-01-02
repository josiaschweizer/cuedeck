import SwiftUI

/// Editing inside a block on the slide, e.g. writing text or choosing the visible part of a picture. Only one block is
/// edited at a time, and it is the only selected one.
protocol BlockEditMode: AnyObject {
    var blockID: String { get }
    /// The overlay stands in for the block, and the keyboard belongs to it.
    var replacesBlock: Bool { get }
    /// Undo name for moving and resizing meanwhile.
    var changeName: String { get }

    /// Lies above the slide, which has the given size.
    func overlay(for block: Block, in size: CGSize, onEnd: @escaping () -> Void) -> AnyView
    /// Above the block's own sections in the inspector.
    func inspector() -> AnyView
    /// The block as handles and dragging should see it.
    func prepared(_ block: Block) -> Block
    /// Dragging inside the block, in percent of the slide.
    func moved(_ block: Block, dx: Double, dy: Double) -> Block
    func resized(_ block: Block, to frame: BlockFrame) -> Block
    func end()
}

extension BlockEditMode {
    var replacesBlock: Bool { false }
    var changeName: String { "Baustein ändern" }
    func inspector() -> AnyView { AnyView(EmptyView()) }
    func prepared(_ block: Block) -> Block { block }
    func moved(_ block: Block, dx: Double, dy: Double) -> Block {
        var block = block
        block.frame = block.frame.offsetBy(dx: dx, dy: dy)
        return block
    }
    func resized(_ block: Block, to frame: BlockFrame) -> Block {
        var block = block
        block.frame = frame
        return block
    }
    func end() {}
}

/// What editing on the slide may need.
struct BlockEditContext {
    let slideID: String
    /// The block was just added.
    let isNew: Bool
    let editor: ProjectEditor
}
