//
//  SlideStage.swift
//  cuedeck
//
//  Gemeinsame Folienbühne für Editor, Referentenansicht und Beamer:
//  16:9, schwarz, darüber eine Ebene für Bausteine (Positionen in Prozent der Folie).
//

import AppKit
import SwiftUI
import WebKit

struct SlideStage<Content: View>: View {
    var blocks: [Block] = []
    /// Wechselt mit der Folie; die Bausteine blenden dann im gleichen Takt wie die Folie über.
    var transitionKey: Int = 0
    /// Überblendung in Sekunden.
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
    /// Folie aus einem Deck (eine WebView für alle Folien, kein Nachladen beim Blättern).
    init(deck slides: [Data?], index: Int?, blocks: [Block] = [], fade: Double = 0) {
        self.blocks = blocks
        self.transitionKey = index ?? -1
        self.fade = fade
        self.content = DeckWebView(slides: slides, index: index, fade: fade)
    }
}

extension SlideStage where Content == SlideBitmapView {
    /// Vorgerenderte Folie (Beamer, Referentenansicht): Wechsel ohne Rechenaufwand.
    init(images: SlideImageCache, index: Int?, blocks: [Block] = [], fade: Double = 0, prefetch: [Int] = []) {
        self.blocks = blocks
        self.transitionKey = index ?? -1
        self.fade = fade
        self.content = SlideBitmapView(cache: images, index: index, fade: fade, prefetch: prefetch)
    }
}

extension SlideStage where Content == SlideView {
    /// Eine einzelne Folie (lädt bei Wechsel neu, ohne Überblendung).
    init(data: Data?, blocks: [Block] = [], renderer: SlideRenderer = .webkit) {
        self.blocks = blocks
        self.content = SlideView(data: data, renderer: renderer)
    }
}

/// Ebene für Bausteine (Timer, iPhone). Inhalte folgen in Phase 3; Positionen sind schon in Prozent umgerechnet.
struct BlockOverlay: View {
    let blocks: [Block]

    var body: some View {
        GeometryReader { geo in
            ForEach(blocks) { block in
                BlockContent(block: block)
                    .frame(width: geo.size.width * block.w / 100, height: geo.size.height * block.h / 100)
                    .position(x: geo.size.width * (block.x + block.w / 2) / 100,
                              y: geo.size.height * (block.y + block.h / 2) / 100)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Platzhalter, bis Phase 3 die Bausteine liefert.
struct BlockContent: View {
    let block: Block
    var body: some View { Color.clear }
}

