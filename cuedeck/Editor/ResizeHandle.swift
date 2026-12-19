import SwiftUI

/// The eight handles around a selected block.
enum ResizeHandle: CaseIterable {
    case topLeading, top, topTrailing, trailing, bottomTrailing, bottom, bottomLeading, leading

    var movesLeft: Bool { self == .topLeading || self == .leading || self == .bottomLeading }
    var movesRight: Bool { self == .topTrailing || self == .trailing || self == .bottomTrailing }
    var movesTop: Bool { self == .topLeading || self == .top || self == .topTrailing }
    var movesBottom: Bool { self == .bottomLeading || self == .bottom || self == .bottomTrailing }

    /// Where the handle sits on the block, 0…1 on each axis.
    var anchor: UnitPoint {
        UnitPoint(x: movesLeft ? 0 : movesRight ? 1 : 0.5, y: movesTop ? 0 : movesBottom ? 1 : 0.5)
    }

    var pointerPosition: FrameResizePosition {
        switch self {
        case .topLeading: .topLeading
        case .top: .top
        case .topTrailing: .topTrailing
        case .trailing: .trailing
        case .bottomTrailing: .bottomTrailing
        case .bottom: .bottom
        case .bottomLeading: .bottomLeading
        case .leading: .leading
        }
    }

    /// Moves the handle's edges by a delta in percent; the opposite edges stay put and the size never drops below
    /// the minimum.
    func resize(_ frame: BlockFrame, dx: Double, dy: Double, minimum: BlockFrame) -> BlockFrame {
        var result = frame
        if movesLeft {
            result.x = min(frame.x + dx, frame.maxX - minimum.w)
            result.w = frame.maxX - result.x
        }
        if movesRight { result.w = max(frame.w + dx, minimum.w) }
        if movesTop {
            result.y = min(frame.y + dy, frame.maxY - minimum.h)
            result.h = frame.maxY - result.y
        }
        if movesBottom { result.h = max(frame.h + dy, minimum.h) }
        return result
    }
}
