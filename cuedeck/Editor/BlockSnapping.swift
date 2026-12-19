import Foundation

/// Aligns a moved or resized block with the slide's edges and center and with the edges and centers of the other
/// blocks on the slide. Works in percent of the slide.
struct BlockSnapping {
    struct Guide: Hashable {
        enum Axis { case vertical, horizontal }
        let axis: Axis
        let position: Double
    }

    let others: [BlockFrame]
    /// Maximum distance to snap, per axis, in percent.
    let thresholdX: Double
    let thresholdY: Double

    func move(_ frame: BlockFrame) -> (BlockFrame, [Guide]) {
        var result = frame
        var guides: [Guide] = []
        if let snap = Self.nearest([frame.x, frame.midX, frame.maxX], targets: xTargets, threshold: thresholdX) {
            result.x += snap.shift
            guides.append(Guide(axis: .vertical, position: snap.target))
        }
        if let snap = Self.nearest([frame.y, frame.midY, frame.maxY], targets: yTargets, threshold: thresholdY) {
            result.y += snap.shift
            guides.append(Guide(axis: .horizontal, position: snap.target))
        }
        return (result, guides)
    }

    /// Snaps only the edges the handle moves.
    func resize(_ frame: BlockFrame, handle: ResizeHandle) -> (BlockFrame, [Guide]) {
        var result = frame
        var guides: [Guide] = []
        if handle.movesLeft, let snap = Self.nearest([frame.x], targets: xTargets, threshold: thresholdX) {
            result.x += snap.shift
            result.w -= snap.shift
            guides.append(Guide(axis: .vertical, position: snap.target))
        }
        if handle.movesRight, let snap = Self.nearest([frame.maxX], targets: xTargets, threshold: thresholdX) {
            result.w += snap.shift
            guides.append(Guide(axis: .vertical, position: snap.target))
        }
        if handle.movesTop, let snap = Self.nearest([frame.y], targets: yTargets, threshold: thresholdY) {
            result.y += snap.shift
            result.h -= snap.shift
            guides.append(Guide(axis: .horizontal, position: snap.target))
        }
        if handle.movesBottom, let snap = Self.nearest([frame.maxY], targets: yTargets, threshold: thresholdY) {
            result.h += snap.shift
            guides.append(Guide(axis: .horizontal, position: snap.target))
        }
        return (result, guides)
    }

    private var xTargets: [Double] { [0, 50, 100] + others.flatMap { [$0.x, $0.midX, $0.maxX] } }
    private var yTargets: [Double] { [0, 50, 100] + others.flatMap { [$0.y, $0.midY, $0.maxY] } }

    /// The smallest shift that puts one of `points` onto a target, if it is within the threshold.
    private static func nearest(
        _ points: [Double], targets: [Double], threshold: Double
    ) -> (
        shift: Double, target: Double
    )? {
        var best: (shift: Double, target: Double)?
        for point in points {
            for target in targets {
                let shift = target - point
                if abs(shift) <= threshold, abs(shift) < abs(best?.shift ?? .infinity) {
                    best = (shift, target)
                }
            }
        }
        return best
    }
}
