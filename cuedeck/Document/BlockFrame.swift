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

    func rect(in size: CGSize) -> CGRect {
        CGRect(
            x: size.width * x / 100, y: size.height * y / 100,
            width: size.width * w / 100, height: size.height * h / 100)
    }

    func offsetBy(dx: Double, dy: Double) -> BlockFrame {
        BlockFrame(x: x + dx, y: y + dy, w: w, h: h)
    }
}
