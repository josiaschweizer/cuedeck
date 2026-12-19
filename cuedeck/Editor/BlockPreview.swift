import Foundation

/// The frame of a block while it is dragged or resized; written to the document only when the gesture ends, so a
/// drag is one undo step.
struct BlockPreview: Equatable {
    let id: String
    let frame: BlockFrame
}
