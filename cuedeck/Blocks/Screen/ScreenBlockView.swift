import SwiftUI

struct ScreenBlockView: View {
    let block: Block
    @Environment(\.blockContext) private var context
    @Environment(\.slideScale) private var scale

    // Colors and sizes from the slide design, in slide pixels.
    private static let textColor = Color(red: 0xF3 / 255, green: 0xF6 / 255, blue: 0xEC / 255)
    private static let islandSize = CGSize(width: 120, height: 34)
    private static let islandTop: CGFloat = 20
    /// The picture reaches 1 slide pixel past the block on every side, so no anti-aliased hairline of the slide's
    /// placeholder shows between picture and bezel.
    private static let bleed: CGFloat = 1

    private var properties: ScreenProperties { block[ScreenProperties.self] }

    var body: some View {
        let bleed = Self.bleed * scale
        let radius = (CGFloat(properties.radius ?? 0) + Self.bleed) * scale
        ZStack(alignment: .top) {
            if let hub = context.sources, let slot = properties.source, let fanout = hub.fanout(for: slot) {
                LiveVideoView(
                    fanout: fanout, fill: properties.fill != "fit", cornerRadius: radius,
                    background: NSColor(background))
                if hub.state(of: slot) != .connected {
                    placeholder("nicht verbunden")
                }
            } else if context.sources != nil {
                placeholder("Quelle «\(properties.source ?? "")» fehlt")
            } else {
                placeholder(slotLabel)
            }
            if properties.island ?? false {
                Capsule()
                    .fill(.black)
                    .frame(width: Self.islandSize.width * scale, height: Self.islandSize.height * scale)
                    .padding(.top, (Self.islandTop + Self.bleed) * scale)
            }
        }
        // Circular like the SVG's rounded rectangles; continuous corners curve inward earlier and leave
        // a sliver of the slide's placeholder visible in the corners.
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
        .padding(-bleed)
    }

    private var background: Color {
        properties.background.flatMap(Color.init(hex:)) ?? .black
    }

    private var slotLabel: String {
        properties.source.flatMap { context.slotLabels[$0] ?? $0 } ?? "Bildschirm"
    }

    private func placeholder(_ title: String) -> some View {
        ZStack {
            background
            Text(title)
                .font(Font(BlockFont.resolve(family: "Geist Mono", weight: "regular", size: 22 * scale)))
                .tracking(22 * scale * 0.02)
                .foregroundStyle(Self.textColor.opacity(0.6))
                .multilineTextAlignment(.center)
                .padding(16 * scale)
        }
    }
}
