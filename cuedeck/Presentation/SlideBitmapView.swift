import AppKit
import QuartzCore
import SwiftUI

/// Shows pre-rendered slide bitmaps from `SlideImageCache`, drawn by Core Animation.
struct SlideBitmapView: NSViewRepresentable {
    let cache: SlideImageCache
    /// nil shows nothing (e.g. after the last slide).
    let index: Int?
    /// Slides to render ahead of time.
    var prefetch: [Int] = []

    func makeNSView(context: Context) -> SlideBitmapHost { SlideBitmapHost() }

    func updateNSView(_ view: SlideBitmapHost, context: Context) {
        view.show(index, from: cache)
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

    func show(_ index: Int?, from cache: SlideImageCache) {
        target = index
        // Reload when the resolution changed (different screen).
        guard index != shown || cache.pixelWidth != shownWidth else { return }
        guard let index else {
            imageLayer.contents = nil
            shown = nil
            return
        }
        if let image = cache.cached(index) {
            imageLayer.contents = image
            shown = index
            shownWidth = cache.pixelWidth
            return
        }
        Task { [weak self] in
            let image = await cache.image(index)
            guard let self, self.target == index else { return }
            self.imageLayer.contents = image
            self.shown = index
            self.shownWidth = cache.pixelWidth
        }
    }
}
