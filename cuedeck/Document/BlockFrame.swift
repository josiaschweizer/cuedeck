import CoreGraphics

/// Position and size of a block in percent of the 1920 × 1080 slide.
nonisolated struct BlockFrame: Equatable {
    static let slideSize = CGSize(width: 1920, height: 1080)

    var x: Double
    var y: Double
    var w: Double
    var h: Double

    var maxX: Double { x + w }
    var maxY: Double { y + h }
    var midX: Double { x + w / 2 }
    var midY: Double { y + h / 2 }

    init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    /// A frame of `size` slide pixels around a point in percent, moved into the slide where it fits.
    init(size: CGSize, centeredAt center: CGPoint) {
        w = size.width / Self.slideSize.width * 100
        h = size.height / Self.slideSize.height * 100
        x = max(min(center.x - w / 2, 100 - w), 0)
        y = max(min(center.y - h / 2, 100 - h), 0)
    }

    /// The smallest frame around all others.
    init?(around frames: [BlockFrame]) {
        guard let first = frames.first else { return nil }
        x = frames.map(\.x).min() ?? first.x
        y = frames.map(\.y).min() ?? first.y
        w = (frames.map(\.maxX).max() ?? first.maxX) - x
        h = (frames.map(\.maxY).max() ?? first.maxY) - y
    }

    func rect(in size: CGSize) -> CGRect {
        CGRect(
            x: size.width * x / 100, y: size.height * y / 100,
            width: size.width * w / 100, height: size.height * h / 100)
    }

    func offsetBy(dx: Double, dy: Double) -> BlockFrame {
        BlockFrame(x: x + dx, y: y + dy, w: w, h: h)
    }
}
