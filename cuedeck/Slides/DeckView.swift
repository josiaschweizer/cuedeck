import SwiftUI

/// The editor's slide picture. SVG slides share one web view; PNG slides are drawn natively, so the web view does
/// not hold dozens of large pictures.
struct DeckView: View {
    let slides: [Data?]
    /// nil shows no slide.
    let index: Int?

    var body: some View {
        let formats = slides.map { $0.flatMap(SlideFormat.init) }
        let shownFormat = index.flatMap { formats.indices.contains($0) ? formats[$0] : nil }
        ZStack {
            if formats.contains(.svg) {
                DeckWebView(
                    slides: zip(slides, formats).map { $1 == .svg ? $0 : nil }, index: shownFormat == .svg ? index : nil
                )
            }
            if shownFormat == .png, let index, let data = slides[index] {
                NativeSlideView(data: data)
            }
        }
    }
}
