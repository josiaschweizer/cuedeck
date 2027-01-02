import SwiftUI

/// The editor's stage: the slide's picture in 16:9 on black, with a block layer on top.
struct SlideStage: View {
    let deck: [SlideSurface]
    let index: Int
    var blocks: [Block] = []
    /// Where the slide's animations are; nil shows the blocks as they were designed.
    var motion: SlideMotion?

    var body: some View {
        ZStack {
            Color.black
            DeckView(slides: deck, index: index)
            BlockOverlay(blocks: blocks, motion: motion, dimsPicture: hasPicture)
                .id(index)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipped()
    }

    /// Dimming the other blocks also dims the slide's picture.
    private var hasPicture: Bool { deck.indices.contains(index) && deck[index].data != nil }
}
