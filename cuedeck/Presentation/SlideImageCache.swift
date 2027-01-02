import AppKit
import OSLog
import SwiftUI
import WebKit

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "SlideImageCache")

/// The projector and presenter view show finished bitmaps instead of live-rendered SVGs: one hidden WKWebView
/// renders each SVG slide once at projector resolution (≈ 100–200 ms), after which a slide change only moves
/// and blends finished pictures. The most recently used slides are cached; neighbors are rendered ahead.
final class SlideImageCache {
    private var slides: [SlideSurface]
    /// Bitmap width in pixels (projector resolution, fitted to 16:9).
    private(set) var pixelWidth: Int
    private let maxImages = 8

    private var images: [Int: CGImage] = [:]
    private var recent: [Int] = []
    private var inFlight: [Int: Task<CGImage?, Never>] = [:]
    private var tail: Task<Void, Never>?
    private var generation = 0
    private let snapshotter = SlideSnapshotter()

    init(slides: [SlideSurface], pixelWidth: Int) {
        self.slides = slides
        self.pixelWidth = max(pixelWidth, 640)
    }

    /// The background of a slide without a picture.
    func color(of index: Int) -> Color? {
        slides.indices.contains(index) && slides[index].data == nil ? slides[index].color : nil
    }

    /// Whether a slide can be shown at once.
    func isReady(_ index: Int) -> Bool {
        images[index] != nil || !slides.indices.contains(index) || color(of: index) != nil
    }

    func cached(_ index: Int) -> CGImage? {
        guard let image = images[index] else { return nil }
        touch(index)
        return image
    }

    /// Returns a slide's bitmap, rendering it if needed (one at a time, never in parallel).
    func image(_ index: Int) async -> CGImage? {
        if let image = cached(index) { return image }
        guard slides.indices.contains(index) else { return nil }
        guard let data = slides[index].data else { return nil }
        if let running = inFlight[index] { return await running.value }

        let requestGeneration = generation
        let width = pixelWidth
        let previous = tail
        let task = Task { [snapshotter] () -> CGImage? in
            await previous?.value
            guard requestGeneration == self.generation else { return nil }
            let start = CFAbsoluteTimeGetCurrent()
            let image =
                if SlideFormat(data) == .png {
                    await Task.detached { SlideFormat.bitmap(ofPNG: data, maxPixels: width) }.value
                } else {
                    await snapshotter.render(data, pixelWidth: width)
                }
            log.debug("Rendered slide \(index + 1) in \(Int((CFAbsoluteTimeGetCurrent() - start) * 1000)) ms")
            return image
        }
        inFlight[index] = task
        tail = Task { _ = await task.value }

        let image = await task.value
        if requestGeneration == generation {
            inFlight[index] = nil
            if let image { store(image, at: index) }
        }
        return image
    }

    /// Renders neighboring slides in the background so "next" fades immediately.
    func prefetch(_ indices: [Int]) {
        for index in indices where images[index] == nil && inFlight[index] == nil {
            Task { _ = await image(index) }
        }
    }

    /// Slides changed (e.g. re-imported): drops only the bitmaps that changed.
    func update(slides newSlides: [SlideSurface]) {
        guard newSlides != slides else { return }
        for index in images.keys where !newSlides.indices.contains(index) || newSlides[index] != slides[index] {
            images[index] = nil
            recent.removeAll { $0 == index }
        }
        slides = newSlides
        resetQueue()
    }

    /// Screen changed: re-renders at the matching resolution.
    func update(pixelWidth newWidth: Int) {
        let width = max(newWidth, 640)
        guard width != pixelWidth else { return }
        pixelWidth = width
        images = [:]
        recent = []
        resetQueue()
    }

    func close() {
        resetQueue()
        images = [:]
        snapshotter.close()
    }

    private func resetQueue() {
        generation += 1
        inFlight = [:]
        tail = nil
    }

    private func store(_ image: CGImage, at index: Int) {
        images[index] = image
        touch(index)
        while recent.count > maxImages {
            images[recent.removeFirst()] = nil
        }
    }

    private func touch(_ index: Int) {
        recent.removeAll { $0 == index }
        recent.append(index)
    }
}

/// Hidden web view outside all screens that renders SVGs into bitmaps.
final class SlideSnapshotter: NSObject, WKNavigationDelegate {
    private let window: NSWindow
    private let webView: WKWebView
    private var loaded: CheckedContinuation<Void, Never>?

    override init() {
        let frame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        window = NSWindow(
            contentRect: frame.offsetBy(dx: -40000, dy: -40000), styleMask: [.borderless],
            backing: .buffered, defer: false)
        webView = WKWebView(frame: frame)
        super.init()
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.isExcludedFromWindowsMenu = true
        window.collectionBehavior = [.transient, .ignoresCycle]
        window.contentView = webView
        webView.navigationDelegate = self
        window.orderFrontRegardless()
    }

    func render(_ data: Data, pixelWidth: Int) async -> CGImage? {
        let html = """
            <!doctype html><html><head><style>
            html,body{margin:0;height:100%;background:#000;overflow:hidden}
            img{width:100%;height:100%;object-fit:contain;display:block}
            </style></head><body><img src="data:image/svg+xml;base64,\(data.base64EncodedString())"></body></html>
            """
        await withCheckedContinuation { continuation in
            loaded?.resume()
            loaded = continuation
            webView.loadHTMLString(html, baseURL: nil)
        }
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = NSNumber(value: Double(pixelWidth) / max(window.backingScaleFactor, 1))
        guard let image = try? await webView.takeSnapshot(configuration: config) else { return nil }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    func close() {
        loaded?.resume()
        loaded = nil
        window.orderOut(nil)
        window.close()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoad() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finishLoad() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishLoad()
    }

    private func finishLoad() {
        loaded?.resume()
        loaded = nil
    }
}
