import SwiftUI

/// The editor's slide: the same stage as on the projector, with the block editor on top while editing is allowed.
struct EditableSlideStage: View {
    let deck: [SlideSurface]
    let index: Int
    let slide: Slide
    let isEditable: Bool
    let selection: SlideSelection
    let editing: SlideEditing
    /// A running preview of the animations.
    let motion: SlideMotion?
    /// Preset of the block that is drawn next.
    let tool: String?
    let showsAnimations: Bool
    /// Called on any click, so the slide area takes keyboard focus.
    let onActivate: () -> Void
    let onPlace: (SlideEditing.Placement) -> Void

    /// Blocks while they are dragged; the document changes only on release, so a drag is one undo step.
    @State private var preview: [Block] = []

    var body: some View {
        // Some edit modes draw their block themselves.
        SlideStage(
            deck: deck, index: index,
            blocks: shownBlocks.filter { selection.mode(for: $0.id)?.replacesBlock != true }, motion: motion
        )
        .overlay {
            if isEditable, motion == nil {
                BlockEditorLayer(
                    slideID: slide.id, blocks: slide.blocks, shownBlocks: shownBlocks,
                    timeline: showsAnimations ? slide.timeline : nil, selection: selection, editing: editing,
                    preview: $preview, onActivate: onActivate)
                if let tool { ToolLayer(tool: tool, editing: editing, onPlace: onPlace) }
            }
        }
    }

    private var shownBlocks: [Block] {
        guard !preview.isEmpty else { return slide.blocks }
        return slide.blocks.map { block in preview.first { $0.id == block.id } ?? block }
    }
}
