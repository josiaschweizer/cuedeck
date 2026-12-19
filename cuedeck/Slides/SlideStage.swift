import SwiftUI

/// Shared slide stage for the editor, presenter view and projector: 16:9, black, with a block layer on top.
struct SlideStage<Content: View>: View {
    var blocks: [Block] = []
    /// Changes with the slide, so blocks cross-fade in step with the slide.
    var transitionKey: Int = 0
    /// Cross-fade duration in seconds.
    var fade: Double = 0
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color.black
            content
            BlockOverlay(blocks: blocks)
                .id(transitionKey)
                .transition(.opacity)
        }
        .animation(fade > 0 ? .easeInOut(duration: fade) : nil, value: transitionKey)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipped()
    }
}

extension SlideStage where Content == DeckWebView {
    /// Slide from a deck: one web view for all slides, no reload when changing slides.
    init(deck slides: [Data?], index: Int?, blocks: [Block] = [], fade: Double = 0) {
        self.blocks = blocks
        self.transitionKey = index ?? -1
        self.fade = fade
        self.content = DeckWebView(slides: slides, index: index, fade: fade)
    }
}

extension SlideStage where Content == SlideBitmapView {
    /// Pre-rendered slide (projector, presenter view): changing slides costs no rendering.
    init(images: SlideImageCache, index: Int?, blocks: [Block] = [], fade: Double = 0, prefetch: [Int] = []) {
        self.blocks = blocks
        self.transitionKey = index ?? -1
        self.fade = fade
        self.content = SlideBitmapView(cache: images, index: index, fade: fade, prefetch: prefetch)
    }
}

/// Live layer above the slide picture. Positions are percentages of the stage, so blocks line up at any size.
struct BlockOverlay: View {
    let blocks: [Block]

    var body: some View {
        GeometryReader { geo in
            ForEach(blocks) { block in
                BlockRegistry.view(for: block)
                    .frame(width: geo.size.width * block.w / 100, height: geo.size.height * block.h / 100)
                    .position(
                        x: geo.size.width * (block.x + block.w / 2) / 100,
                        y: geo.size.height * (block.y + block.h / 2) / 100)
            }
            .environment(\.slideScale, geo.size.width / 1920)
        }
        .allowsHitTesting(false)
    }
}
