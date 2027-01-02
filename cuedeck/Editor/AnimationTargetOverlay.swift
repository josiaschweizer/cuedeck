import SwiftUI

/// Shows where a "change" step brings its block. The frame can be dragged, and its corner changes the size.
struct AnimationTargetOverlay: View {
    let step: SlideAnimation
    let block: Block
    let size: CGSize
    let editing: SlideEditing

    /// The target during a drag; the document changes only on release, so a drag is one undo step.
    @State private var dragged: AnimationTarget?

    private static let minimumScale = 0.05

    private var target: AnimationTarget { dragged ?? step.target ?? AnimationTarget() }
    private var base: CGRect { block.frame.rect(in: size) }

    var body: some View {
        let scale = target.scale ?? 1
        let center = CGPoint(
            x: base.midX + (target.dx ?? 0) / 100 * size.width, y: base.midY + (target.dy ?? 0) / 100 * size.height)
        let width = max(base.width * scale, 8)
        let height = max(base.height * scale, 8)
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: base.midX, y: base.midY))
                path.addLine(to: center)
            }
            .stroke(.purple, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            .allowsHitTesting(false)
            Rectangle()
                .fill(.purple.opacity(0.12))
                .strokeBorder(.purple, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                .frame(width: width, height: height)
                .contentShape(Rectangle())
                .rotationEffect(.degrees(block.rotation ?? 0))
                .position(center)
                .gesture(moveGesture)
                .help("Ziel der Animation: ziehen verschiebt, die Ecke ändert die Grösse")
            Circle()
                .fill(.white)
                .strokeBorder(.purple, lineWidth: 1.5)
                .frame(width: 10, height: 10)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
                .position(x: center.x + width / 2, y: center.y + height / 2)
                .gesture(scaleGesture(around: center))
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                var new = step.target ?? AnimationTarget()
                new.dx = Self.moved(
                    new.dx, by: value.translation.width / size.width, pixels: BlockFrame.slideSize.width)
                new.dy = Self.moved(
                    new.dy, by: value.translation.height / size.height, pixels: BlockFrame.slideSize.height)
                dragged = new
            }
            .onEnded { _ in finish() }
    }

    private func scaleGesture(around center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(BlockEditorLayer.space))
            .onChanged { value in
                // Along the diagonal, so that also flat blocks such as lines react evenly.
                let half = CGVector(dx: base.width / 2, dy: base.height / 2)
                let length = half.dx * half.dx + half.dy * half.dy
                guard length > 0 else { return }
                let reach = (value.location.x - center.x) * half.dx + (value.location.y - center.y) * half.dy
                var new = step.target ?? AnimationTarget()
                new.scale = max((reach / length * 100).rounded() / 100, Self.minimumScale)
                dragged = new
            }
            .onEnded { _ in finish() }
    }

    /// In percent, on whole slide pixels.
    private static func moved(_ value: Double?, by fraction: Double, pixels: Double) -> Double {
        (((value ?? 0) / 100 + fraction) * pixels).rounded() / pixels * 100
    }

    private func finish() {
        if let dragged { editing.updateAnimation(step.id, "Ziel ändern") { $0.target = dragged } }
        dragged = nil
    }
}
