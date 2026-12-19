import AppKit
import SwiftUI
import WebKit

/// One WKWebView with all slides of the deck stacked as <img> elements. Changing slides only toggles visibility
/// via JavaScript (CSS fade) without reloading, so each view runs one WebKit process instead of one per slide.
struct DeckWebView: NSViewRepresentable {
    let slides: [Data?]
    /// nil shows no slide (e.g. after the last slide).
    let index: Int?
    /// Cross-fade duration in seconds.
    var fade: Double = 0

    func makeNSView(context: Context) -> DeckWebViewHost { DeckWebViewHost() }

    func updateNSView(_ view: DeckWebViewHost, context: Context) {
        view.update(slides: slides, index: index ?? -1, fadeMs: Int(fade * 1000))
    }
}

final class DeckWebViewHost: SlideWebView, WKNavigationDelegate {
    private var loadedSlides: [Data?]?
    private var isReady = false
    private var shownIndex = Int.min
    private var pending: (index: Int, fadeMs: Int)?

    override init() {
        super.init()
        navigationDelegate = self
    }

    func update(slides: [Data?], index: Int, fadeMs: Int) {
        if loadedSlides != slides {
            loadedSlides = slides
            isReady = false
            shownIndex = Int.min
            pending = (index, 0)
            loadHTMLString(Self.html(for: slides, initial: index), baseURL: nil)
            return
        }
        guard index != shownIndex else { return }
        if isReady {
            show(index, fadeMs: fadeMs)
        } else {
            pending = (index, 0)
        }
    }

    private func show(_ index: Int, fadeMs: Int) {
        shownIndex = index
        evaluateJavaScript("show(\(index), \(max(fadeMs, 0)))")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isReady = true
        if let pending {
            self.pending = nil
            show(pending.index, fadeMs: pending.fadeMs)
        }
    }

    private static func html(for slides: [Data?], initial: Int) -> String {
        var imgs = ""
        for (i, data) in slides.enumerated() {
            let src = data.map { "data:image/svg+xml;base64,\($0.base64EncodedString())" } ?? ""
            let visible = i == initial ? " style=\"opacity:1;z-index:1\"" : ""
            imgs += "<img src=\"\(src)\"\(visible)>"
        }
        return """
            <!doctype html><html><head><style>
            html,body{margin:0;height:100%;background:#000;overflow:hidden}
            img{position:absolute;inset:0;width:100%;height:100%;object-fit:contain;display:block;opacity:0}
            img[src=""]{visibility:hidden}
            </style></head><body>\(imgs)<script>
            let cur = \(initial), z = 2;
            function show(i, ms) {
              const imgs = document.images;
              if (i === cur) return;
              const old = cur;
              cur = i;
              const hideOthers = () => {
                if (cur !== i) return;
                for (let k = 0; k < imgs.length; k++) if (k !== i) {
                  imgs[k].style.transition = 'none';
                  imgs[k].style.opacity = 0;
                }
              };
              const n = imgs[i];
              if (!n) { hideOthers(); return; }
              // Fade the new slide in on top while the old one stays visible below, so there is no dip to black.
              n.style.zIndex = ++z;
              const fade = ms > 0 && imgs[old];
              n.style.transition = fade ? 'opacity ' + ms + 'ms ease-in-out' : 'none';
              n.style.opacity = 1;
              if (fade) setTimeout(hideOthers, ms + 30); else hideOthers();
            }
            </script></body></html>
            """
    }
}
