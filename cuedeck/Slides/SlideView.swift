import AppKit
import SwiftUI
import WebKit

enum SlideRenderer: String, CaseIterable, Identifiable {
    case native = "Systemeigen"
    case webkit = "WebKit"
    var id: String { rawValue }
}

/// Shows one slide at 16:9. WebKit is the default (full SVG support including Figma filters);
/// native rendering remains for thumbnails and the prototype lab.
struct SlideView: View {
    let data: Data?
    var renderer: SlideRenderer = .webkit
    /// Limits decoded PNGs; vectors are not affected.
    var maxPixels: Int?
    /// Shown without a picture.
    var background = Color.black

    var body: some View {
        ZStack {
            data == nil ? background : Color.black
            if let data {
                switch renderer {
                case .native: NativeSlideView(data: data, maxPixels: maxPixels)
                case .webkit: WebSVGView(data: data)
                }
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
    }
}

/// NSImageView redraws an SVG as vectors at any size, so it stays sharp.
struct NativeSlideView: NSViewRepresentable {
    let data: Data
    var maxPixels: Int?

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.imageFrameStyle = .none
        view.isEditable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        guard context.coordinator.loaded != data else { return }
        context.coordinator.loaded = data
        if SlideFormat(data) == .png, let maxPixels {
            view.image = SlideFormat.bitmap(ofPNG: data, maxPixels: maxPixels).map { NSImage(cgImage: $0, size: .zero) }
        } else {
            view.image = NSImage(data: data)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var loaded: Data? }
}

/// WKWebView without mouse interaction and without a white background before loading.
class SlideWebView: WKWebView {
    init() {
        super.init(frame: .zero, configuration: WKWebViewConfiguration())
        setValue(false, forKey: "drawsBackground")
        underPageBackgroundColor = .black
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    /// Clicks go to the view below (focus in the editor, "next" on the projector).
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func loadSVG(_ data: Data) {
        let html = """
            <!doctype html><html><head><style>
            html,body{margin:0;height:100%;background:transparent;overflow:hidden}
            img{width:100%;height:100%;object-fit:contain;display:block}
            </style></head><body><img src="data:image/svg+xml;base64,\(data.base64EncodedString())"></body></html>
            """
        loadHTMLString(html, baseURL: nil)
    }
}

struct WebSVGView: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> SlideWebView { SlideWebView() }

    func updateNSView(_ view: SlideWebView, context: Context) {
        guard context.coordinator.loaded != data else { return }
        context.coordinator.loaded = data
        view.loadSVG(data)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var loaded: Data? }
}
