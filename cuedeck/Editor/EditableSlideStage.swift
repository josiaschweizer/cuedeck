import SwiftUI

/// The editor's slide: the same stage as on the projector, with the block editor on top while editing is allowed.
struct EditableSlideStage: View {
    let deck: [SlideSurface]
    let index: Int
    let blocks: [Block]
    let isEditable: Bool
    @Binding var selection: String?
    let editing: SlideEditing
    let onActivate: () -> Void

    @State private var preview: BlockPreview?

    var body: some View {
        SlideStage(deck: deck, index: index, blocks: displayedBlocks)
            .overlay {
                if isEditable {
                    BlockEditorLayer(
                        blocks: blocks, selection: $selection, preview: $preview,
                        onCommit: { id, frame, actionName in editing.setFrame(id, to: frame, actionName: actionName) },
                        onDrop: { typeID, center in
                            selection = editing.add(type: typeID, at: center)
                            onActivate()
                        },
                        onActivate: onActivate)
                }
            }
    }

    private var displayedBlocks: [Block] {
        guard let preview else { return blocks }
        return blocks.map { block in
            guard block.id == preview.id else { return block }
            var moved = block
            moved.frame = preview.frame
            return moved
        }
    }
}
