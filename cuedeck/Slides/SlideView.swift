//
//  SlideView.swift
//  cuedeck
//
//  Zeigt eine SVG-Folie im Format 16:9. Standard ist WebKit (volle SVG-Unterstützung inkl. Figma-Filter);
//  systemeigen über NSImage bleibt für Vorschaubilder und das Prototyp-Labor.
//

import AppKit
import SwiftUI
import WebKit

enum SlideRenderer: String, CaseIterable, Identifiable {
    case native = "Systemeigen"
    case webkit = "WebKit"
    var id: String { rawValue }
}

struct SlideView: View {
    let data: Data?
    var renderer: SlideRenderer = .webkit

    var body: some View {
        ZStack {
            Color.black
            if let data {
                switch renderer {
                case .native: NativeSVGView(data: data)
                case .webkit: WebSVGView(data: data)
                }
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
    }
}

/// NSImageView zeichnet die SVG-Darstellung bei jeder Grösse neu als Vektor, daher scharf auf dem Beamer.
struct NativeSVGView: NSViewRepresentable {
    let data: Data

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
        view.image = NSImage(data: data)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var loaded: Data? }
}

/// WKWebView ohne Maus-Interaktion und ohne weissen Hintergrund vor dem Laden.
class SlideWebView: WKWebView {
    init() {
        super.init(frame: .zero, configuration: WKWebViewConfiguration())
        setValue(false, forKey: "drawsBackground")
        underPageBackgroundColor = .black
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    /// Klicks gehen an die darunterliegende Ansicht (Fokus im Editor, «weiter» auf dem Beamer).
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
