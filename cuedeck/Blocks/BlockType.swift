import SwiftUI

/// One entry of the block registry: how a type is shown in the palette, created and drawn.
struct BlockType: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    /// Size in slide pixels when placed from the palette.
    let defaultSize: CGSize
    /// Fills in type-specific fields. May add a timer or source slot to the project so a new block works at once.
    let configure: (inout Block, inout ProjectModel) -> Void
    let makeView: (Block) -> AnyView

    /// A new block of this type centered on `center` (percent of the slide), kept inside the slide.
    func makeBlock(centeredAt center: CGPoint, in project: inout ProjectModel) -> Block {
        let w = defaultSize.width / BlockFrame.slideSize.width * 100
        let h = defaultSize.height / BlockFrame.slideSize.height * 100
        let x = min(max(center.x - w / 2, 0), 100 - w)
        let y = min(max(center.y - h / 2, 0), 100 - h)
        var block = Block(type: id, x: x, y: y, w: w, h: h)
        configure(&block, &project)
        return block
    }
}
