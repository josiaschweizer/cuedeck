//
//  SlideBitmapView.swift
//  cuedeck
//
//  Zeigt gerenderte Folien-Bitmaps aus dem SlideImageCache; Wechsel per Core-Animation-Überblendung.
//

import AppKit
import QuartzCore
import SwiftUI

struct SlideBitmapView: NSViewRepresentable {
    let cache: SlideImageCache
    /// nil = nichts zeigen (z. B. «Ende der Präsentation»).
    let index: Int?
    /// Überblendung in Sekunden.
    var fade: Double = 0
    /// Folien, die schon vorbereitet werden sollen.
    var prefetch: [Int] = []

    func makeNSView(context: Context) -> SlideBitmapHost { SlideBitmapHost() }

    func updateNSView(_ view: SlideBitmapHost, context: Context) {
        view.show(index, from: cache, fade: fade)
        cache.prefetch(prefetch)
    }
}

final class SlideBitmapHost: NSView {
    private let imageLayer = CALayer()
    private var shown: Int?
    private var target: Int?
    private var shownWidth = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        imageLayer.contentsGravity = .resizeAspect
        imageLayer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(imageLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        imageLayer.frame = bounds
    }

    func show(_ index: Int?, from cache: SlideImageCache, fade: Double) {
        target = index
        // Neu laden, wenn die Auflösung gewechselt hat (anderer Bildschirm).
        guard index != shown || cache.pixelWidth != shownWidth else { return }
        guard let index else {
            setImage(nil, fade: 0)
            shown = nil
            return
        }
        if let image = cache.cached(index) {
            setImage(image, fade: fade)
            shown = index
            shownWidth = cache.pixelWidth
            return
        }
        Task { [weak self] in
            let image = await cache.image(index)
            guard let self, self.target == index else { return }
            self.setImage(image, fade: self.shown == nil ? 0 : fade)
            self.shown = index
            self.shownWidth = cache.pixelWidth
        }
    }

    private func setImage(_ image: CGImage?, fade: Double) {
        if fade > 0 {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = fade
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            imageLayer.add(transition, forKey: "fade")
        }
        imageLayer.contents = image
    }
}
