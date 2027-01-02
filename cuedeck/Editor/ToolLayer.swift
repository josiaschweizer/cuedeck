import SwiftUI

/// Above the slide while a tool is picked: a click places the block, dragging draws it. ⇧ keeps it square, or a line at
/// steps of 45 degrees.
struct ToolLayer: View {
    let tool: String
    let editing: SlideEditing
    let onPlace: (SlideEditing.Placement) -> Void

    @State private var draft: Block?

    private static let clickTolerance: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.clear
                if let draft { BlockOverlay(blocks: [draft]) }
            }
            .contentShape(Rectangle())
            .pointerStyle(.rectSelection)
            .gesture(gesture(in: geo.size))
        }
        .accessibilityHidden(true)
    }

    private func gesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard case .corners(let start, let end) = placement(of: value, in: size) else {
                    draft = nil
                    return
                }
                var block = editing.draft(tool, at: .corners(start, end))
                // The same view all the time.
                block?.id = "draft"
                draft = block
            }
            .onEnded { value in
                draft = nil
                guard size.width > 0, size.height > 0 else { return }
                onPlace(placement(of: value, in: size))
            }
    }

    private func placement(of value: DragGesture.Value, in size: CGSize) -> SlideEditing.Placement {
        let percent = { (point: CGPoint) in
            CGPoint(x: point.x / size.width * 100, y: point.y / size.height * 100)
        }
        let (dx, dy) = (value.translation.width, value.translation.height)
        guard hypot(dx, dy) >= Self.clickTolerance else { return .center(percent(value.startLocation)) }
        var end = value.location
        if NSEvent.modifierFlags.contains(.shift) {
            end = constrained(from: value.startLocation, dx: dx, dy: dy)
        }
        return .corners(percent(value.startLocation), percent(end))
    }

    /// Blocks with their own handles are lines, which follow an angle; all others become square.
    private func constrained(from start: CGPoint, dx: CGFloat, dy: CGFloat) -> CGPoint {
        let origin = SlideEditing.Placement.center(CGPoint(x: 50, y: 50))
        let isLine =
            editing.draft(tool, at: origin).flatMap { BlockRegistry.definition(for: $0)?.handles(of: $0) } != nil
        if isLine {
            let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * .pi / 4
            let length = dx * cos(angle) + dy * sin(angle)
            return CGPoint(x: start.x + length * cos(angle), y: start.y + length * sin(angle))
        }
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
    }
}
