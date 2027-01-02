import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Interaction layer above the editor's slide: outlines, selection, dragging, resize handles, snapping guides, text
/// editing and dropping blocks or pictures. Holding ⌥ while dragging turns snapping off.
struct BlockEditorLayer: View {
    let slideID: String
    let blocks: [Block]
    /// With the changes of a running drag.
    let shownBlocks: [Block]
    /// nil hides the numbers of the clicks.
    let timeline: SlideTimeline?
    let selection: SlideSelection
    let editing: SlideEditing
    @Binding var preview: [Block]
    let onActivate: () -> Void

    /// The blocks a running drag started with.
    @State private var origins: [Block] = []
    @State private var guides: [BlockSnapping.Guide] = []
    @State private var hoveredID: String?
    @State private var isDropTargeted = false
    @State private var marquee: CGRect?
    @State private var idsBeforeMarquee: Set<String> = []

    static let space = "blockEditor"
    private static let snapDistance: CGFloat = 6
    private static let clickTolerance: CGFloat = 2
    private static let handleSize: CGFloat = 8
    private static let outlineMargin: CGFloat = 6
    /// Smallest block size in slide pixels.
    private static let minimumPixels: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(marqueeGesture(in: size))
                ForEach(shownBlocks) { block in
                    if selection.mode(for: block.id)?.replacesBlock != true { outline(for: block, in: size) }
                }
                if let block = shownBlocks.first(where: { $0.id == selection.single }) {
                    let mode = selection.mode(for: block.id)
                    if let mode, !mode.replacesBlock { mode.overlay(for: block, in: size, onEnd: endEditing) }
                    handles(for: block, in: size)
                    if let mode, mode.replacesBlock { mode.overlay(for: block, in: size, onEnd: endEditing) }
                }
                ForEach(shownBlocks) { animationBadge(for: $0, in: size) }
                if let step = editing.animations.first(where: { $0.id == selection.step && $0.kind == "change" }),
                    let block = shownBlocks.first(where: { $0.id == step.element })
                {
                    AnimationTargetOverlay(step: step, block: block, size: size, editing: editing)
                }
                guideLines(in: size)
                marqueeFrame
                if isDropTargeted {
                    Rectangle()
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(.named(Self.space))
            .onDrop(of: [.fileURL, .image, .plainText], isTargeted: $isDropTargeted) { providers, location in
                drop(providers, at: location, in: size)
            }
        }
    }

    // MARK: - Dropping

    private func drop(_ providers: [NSItemProvider], at location: CGPoint, in size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let center = CGPoint(x: location.x / size.width * 100, y: location.y / size.height * 100)
        let contents = BlockRegistry.contents(of: NSPasteboard(name: .drag), onlyFiles: true)
        if !contents.isEmpty {
            select(editing.add(contents, at: center))
            return true
        }
        guard let provider = providers.first(where: { $0.canLoadObject(ofClass: String.self) }) else { return false }
        _ = provider.loadObject(ofClass: String.self) { text, _ in
            guard let preset = text.flatMap(FloatingBar.preset(fromDropped:)) else { return }
            Task { @MainActor in
                if let id = editing.add(preset, at: .center(center)) { select([id]) }
            }
        }
        return true
    }

    private func select(_ ids: Set<String>) {
        selection.ids = ids
        onActivate()
    }

    private func endEditing() {
        selection.endEditing()
        onActivate()
    }

    // MARK: - Selecting with a frame

    private func marqueeGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if marquee == nil {
                    idsBeforeMarquee = NSEvent.modifierFlags.contains(.shift) ? selection.ids : []
                    selection.endEditing()
                    onActivate()
                }
                let frame = CGRect(
                    x: min(value.startLocation.x, value.location.x), y: min(value.startLocation.y, value.location.y),
                    width: abs(value.translation.width), height: abs(value.translation.height))
                marquee = frame
                // A line can have no height, so it gets one here.
                let touched = blocks.filter {
                    $0.frame.rect(in: size).insetBy(dx: -0.5, dy: -0.5).intersects(frame)
                }
                let isClick = frame.width < Self.clickTolerance && frame.height < Self.clickTolerance
                let ids = idsBeforeMarquee.union(isClick ? [] : touched.map(\.id))
                if selection.ids != ids { selection.ids = ids }
            }
            .onEnded { _ in marquee = nil }
    }

    @ViewBuilder
    private var marqueeFrame: some View {
        if let marquee, max(marquee.width, marquee.height) >= Self.clickTolerance {
            Rectangle()
                .fill(Color.accentColor.opacity(0.15))
                .strokeBorder(Color.accentColor, lineWidth: 1)
                .frame(width: marquee.width, height: marquee.height)
                .position(x: marquee.midX, y: marquee.midY)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Outlines and moving

    @ViewBuilder
    private func outline(for block: Block, in size: CGSize) -> some View {
        let rect = block.frame.rect(in: size)
        let isSelected = selection.ids.contains(block.id)
        let isActive = isSelected || block.id == hoveredID
        let definition = BlockRegistry.definition(for: block)
        let isDashed = !isActive && definition?.hasDashedOutline == true
        let outline = definition?.outline(of: block)
        let shape = hitShape(outline, of: block, in: size)
        ZStack {
            if outline != nil {
                if isActive { shape.stroke(Color.accentColor.opacity(0.35), lineWidth: 1) }
            } else if isActive || isDashed {
                Rectangle()
                    .strokeBorder(
                        isActive ? Color.accentColor : Color.white.opacity(0.55),
                        style: StrokeStyle(lineWidth: isSelected ? 2 : 1, dash: isDashed ? [4, 3] : [])
                    )
                    .shadow(color: .black.opacity(0.6), radius: 0.5)
            }
        }
        .frame(width: max(rect.width, 6), height: max(rect.height, 6))
        .contentShape(shape)
        .onHover { inside in
            if inside {
                hoveredID = block.id
            } else if hoveredID == block.id {
                hoveredID = nil
            }
        }
        .gesture(moveGesture(for: block, in: size))
        .rotationEffect(.degrees(block.rotation ?? 0))
        .position(x: rect.midX, y: rect.midY)
        .help(BlockRegistry.title(of: block))
        .accessibilityLabel(BlockRegistry.title(of: block))
    }

    /// The frame, or the type's own outline with some space around it.
    private func hitShape(_ outline: Path?, of block: Block, in size: CGSize) -> Path {
        let rect = block.frame.rect(in: size)
        let frame = CGRect(x: 0, y: 0, width: max(rect.width, 6), height: max(rect.height, 6))
        guard let outline else { return Path(frame) }
        let scale = size.width / BlockFrame.slideSize.width
        let transform = CGAffineTransform(
            translationX: (frame.width - rect.width) / 2, y: (frame.height - rect.height) / 2
        ).scaledBy(x: scale, y: scale)
        let area = outline.applying(transform)
        return area.union(area.strokedPath(StrokeStyle(lineWidth: Self.outlineMargin * 2, lineCap: .round)))
    }

    /// The numbers of the clicks that animate the block.
    @ViewBuilder
    private func animationBadge(for block: Block, in size: CGSize) -> some View {
        let clicks = timeline?.clicks(of: block.id) ?? []
        if !clicks.isEmpty {
            let rect = block.frame.rect(in: size)
            Text(clicks.map { $0 == 0 ? "Auto" : String($0) }.joined(separator: " · "))
                .font(.caption2.bold())
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.purple, in: Capsule())
                .fixedSize()
                // Above the block's top left corner, or inside the slide where there is no space above.
                .position(x: max(rect.minX + 12, 16), y: max(rect.minY - 12, 10))
                .allowsHitTesting(false)
                .accessibilityLabel("Animiert: Klick \(clicks.map(String.init).joined(separator: ", "))")
        }
    }

    private func moveGesture(for block: Block, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if origins.isEmpty { beginMove(of: block) }
                // A click selects only; without this, snapping could shift a block that was merely clicked.
                guard !origins.isEmpty, size.width > 0, size.height > 0,
                    hypot(value.translation.width, value.translation.height) >= Self.clickTolerance
                else {
                    preview = []
                    guides = []
                    return
                }
                let dx = value.translation.width / size.width * 100
                let dy = value.translation.height / size.height * 100
                if let mode = selection.mode(for: block.id) {
                    preview = origins.map { mode.moved($0, dx: dx, dy: dy) }
                    return
                }
                guard let origin = BlockFrame(around: origins.map(\.frame)) else { return }
                let moved = origin.offsetBy(dx: dx, dy: dy)
                let (frame, newGuides) = snappingEnabled ? snapping(in: size).move(moved) : (moved, [])
                guides = newGuides
                preview = origins.map { block in
                    var block = block
                    block.frame = block.frame.offsetBy(dx: frame.x - origin.x, dy: frame.y - origin.y)
                    return block
                }
            }
            .onEnded { value in
                let isClick = preview.isEmpty
                finishDrag(selection.mode?.changeName ?? "Verschieben")
                guard isClick, !NSEvent.modifierFlags.contains(.shift) else { return }
                if (NSApp.currentEvent?.clickCount ?? 1) >= 2 {
                    selection.toggleEditing(block, in: editing)
                } else {
                    selection.ids = [block.id]
                }
            }
    }

    private func beginMove(of block: Block) {
        if let mode = selection.mode(for: block.id) {
            origins = [mode.prepared(block)]
            onActivate()
            return
        }
        selection.click(block.id, extends: isShiftDown)
        onActivate()
        guard selection.ids.contains(block.id) else { return }
        origins = blocks.filter { selection.ids.contains($0.id) }
    }

    // MARK: - Resizing

    private func handle(at point: CGPoint) -> some View {
        Rectangle()
            .fill(.white)
            .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 1))
            .frame(width: Self.handleSize, height: Self.handleSize)
            // A larger invisible hit area than the drawn square.
            .frame(width: Self.handleSize * 2, height: Self.handleSize * 2)
            .contentShape(Rectangle())
            .position(point)
    }

    @ViewBuilder
    private func handles(for block: Block, in size: CGSize) -> some View {
        if let points = BlockRegistry.definition(for: block)?.handles(of: block) {
            ForEach(points) { point in
                handle(at: CGPoint(x: point.position.x / 100 * size.width, y: point.position.y / 100 * size.height))
                    .gesture(pointGesture(for: block, handle: point.id, in: size))
            }
        } else {
            let rect = (selection.mode(for: block.id)?.prepared(block) ?? block).frame.rect(in: size)
            ForEach(ResizeHandle.allCases, id: \.self) { handle in
                self.handle(
                    at: CGPoint(
                        x: rect.minX + rect.width * handle.anchor.x, y: rect.minY + rect.height * handle.anchor.y)
                )
                .pointerStyle(.frameResize(position: handle.pointerPosition))
                .gesture(resizeGesture(for: block, handle: handle, in: size))
            }
        }
    }

    private func resizeGesture(for block: Block, handle: ResizeHandle, in size: CGSize) -> some Gesture {
        // Without a minimum distance a mere click stays with the handle and does not end editing.
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard !origins.isEmpty || value.translation != .zero else { return }
                let mode = selection.mode(for: block.id)
                if origins.isEmpty { origins = [mode?.prepared(block) ?? block] }
                guard let origin = origins.first, size.width > 0, size.height > 0 else { return }
                let minimum = BlockFrame(
                    x: 0, y: 0, w: Self.minimumPixels / BlockFrame.slideSize.width * 100,
                    h: Self.minimumPixels / BlockFrame.slideSize.height * 100)
                var resized = handle.resize(
                    origin.frame, dx: value.translation.width / size.width * 100,
                    dy: value.translation.height / size.height * 100, minimum: minimum)
                let keepsProportions = BlockRegistry.definition(for: block)?.keepsProportions == true
                let keepsShape = mode == nil && handle.isCorner && keepsProportions != isShiftDown
                if keepsShape { resized = handle.keepingShape(of: origin.frame, in: resized) }
                var (frame, newGuides) =
                    snappingEnabled && !keepsShape
                    ? snapping(in: size).resize(resized, handle: handle) : (resized, [])
                if frame.w < minimum.w || frame.h < minimum.h {
                    frame = resized
                    newGuides = []
                }
                guides = newGuides
                var changed = origin
                changed.frame = frame
                preview = [mode?.resized(origin, to: frame) ?? changed]
            }
            .onEnded { _ in
                finishDrag(selection.mode?.changeName ?? "Grösse ändern")
            }
    }

    private func pointGesture(for block: Block, handle id: Int, in size: CGSize) -> some Gesture {
        // Without a minimum distance a mere click stays with the handle and does not end editing.
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard !origins.isEmpty || value.translation != .zero else { return }
                if origins.isEmpty { origins = [block] }
                guard let origin = origins.first, size.width > 0, size.height > 0,
                    let handle = BlockRegistry.definition(for: origin)?.handles(of: origin)?.first(where: {
                        $0.id == id
                    })
                else { return }
                var point = CGPoint(
                    x: handle.position.x + value.translation.width / size.width * 100,
                    y: handle.position.y + value.translation.height / size.height * 100)
                guides = []
                if isShiftDown {
                    point = Self.straightened(point, from: handle.anchor)
                } else if snappingEnabled {
                    let anchor = BlockFrame(x: handle.anchor.x, y: handle.anchor.y, w: 0, h: 0)
                    let snapped = snapping(in: size, also: [anchor])
                        .move(BlockFrame(x: point.x, y: point.y, w: 0, h: 0))
                    point = CGPoint(x: snapped.0.x, y: snapped.0.y)
                    guides = snapped.1
                }
                preview = [handle.move(origin, point)]
            }
            .onEnded { _ in finishDrag("\(BlockRegistry.title(of: block)) ändern") }
    }

    /// The closest direction in steps of 45 degrees.
    private static func straightened(_ point: CGPoint, from fixed: CGPoint) -> CGPoint {
        let slide = BlockFrame.slideSize
        let (dx, dy) = ((point.x - fixed.x) * slide.width, (point.y - fixed.y) * slide.height)
        let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * .pi / 4
        let length = dx * cos(angle) + dy * sin(angle)
        return CGPoint(
            x: fixed.x + length * cos(angle) / slide.width, y: fixed.y + length * sin(angle) / slide.height)
    }

    private func finishDrag(_ actionName: String) {
        if !preview.isEmpty, preview != origins { editing.replace(preview, actionName) }
        preview = []
        origins = []
        guides = []
    }

    // MARK: - Snapping

    private var isShiftDown: Bool { NSEvent.modifierFlags.contains(.shift) }
    private var snappingEnabled: Bool { !NSEvent.modifierFlags.contains(.option) }

    /// Snaps to all blocks that are not being dragged.
    private func snapping(in size: CGSize, also others: [BlockFrame] = []) -> BlockSnapping {
        let dragged = Set(origins.map(\.id))
        return BlockSnapping(
            others: blocks.filter { !dragged.contains($0.id) }.map(\.frame) + others,
            thresholdX: Self.snapDistance / size.width * 100,
            thresholdY: Self.snapDistance / size.height * 100)
    }

    private func guideLines(in size: CGSize) -> some View {
        Path { path in
            for guide in guides {
                switch guide.axis {
                case .vertical:
                    let x = size.width * guide.position / 100
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                case .horizontal:
                    let y = size.height * guide.position / 100
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
            }
        }
        .stroke(Color.pink, lineWidth: 1)
        .allowsHitTesting(false)
    }
}
