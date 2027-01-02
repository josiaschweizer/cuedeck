import CoreGraphics

/// A line with its arrow heads in slide pixels, relative to the block. Same rules as `line-geometry.ts` in the web
/// version.
nonisolated struct LineGeometry {
    /// The end points of the whole line.
    let start: CGPoint
    let end: CGPoint
    /// The drawn part: it ends inside the arrow heads, so that their points stay sharp.
    private(set) var lineStart: CGPoint
    private(set) var lineEnd: CGPoint
    /// Triangles.
    private(set) var heads: [[CGPoint]] = []

    init(_ block: Block) {
        let properties = block[LineProperties.self]
        let size = CGSize(
            width: block.w / 100 * BlockFrame.slideSize.width, height: block.h / 100 * BlockFrame.slideSize.height)
        let isFlipped = properties.isFlipped
        start = CGPoint(x: 0, y: isFlipped ? size.height : 0)
        end = CGPoint(x: size.width, y: isFlipped ? 0 : size.height)
        lineStart = start
        lineEnd = end
        let distance = hypot(end.x - start.x, end.y - start.y)
        guard distance > 0 else { return }
        let direction = CGPoint(x: (end.x - start.x) / distance, y: (end.y - start.y) / distance)
        let length = max((properties.stroke.width ?? Stroke.defaultWidth) * 3.5, 14)
        if properties.startCap == "arrow" {
            heads.append(Self.head(at: start, direction: direction, length: length))
            lineStart = Self.move(start, along: direction, by: min(length * 0.8, distance / 2))
        }
        if properties.endCap == "arrow" {
            heads.append(Self.head(at: end, direction: CGPoint(x: -direction.x, y: -direction.y), length: length))
            lineEnd = Self.move(end, along: direction, by: -min(length * 0.8, distance / 2))
        }
    }

    private static func move(_ point: CGPoint, along direction: CGPoint, by distance: CGFloat) -> CGPoint {
        CGPoint(x: point.x + direction.x * distance, y: point.y + direction.y * distance)
    }

    /// `direction` goes from the tip into the line.
    private static func head(at tip: CGPoint, direction: CGPoint, length: CGFloat) -> [CGPoint] {
        let base = move(tip, along: direction, by: length)
        let side = CGPoint(x: -direction.y, y: direction.x)
        return [tip, move(base, along: side, by: length * 0.45), move(base, along: side, by: -length * 0.45)]
    }
}
