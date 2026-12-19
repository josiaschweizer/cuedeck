import AppKit
import SwiftUI

/// Interaction layer above the editor's slide: outlines, selection, dragging, resize handles, snapping guides and
/// dropping blocks from the palette. Holding ⌥ while dragging turns snapping off.
struct BlockEditorLayer: View {
    let blocks: [Block]
    @Binding var selection: String?
    @Binding var preview: BlockPreview?
    let onCommit: (_ id: String, _ frame: BlockFrame, _ actionName: String) -> Void
    let onDrop: (_ typeID: String, _ center: CGPoint) -> Void
    /// Called on any click, so the slide area takes keyboard focus.
    let onActivate: () -> Void

    @State private var dragOrigin: BlockFrame?
    @State private var guides: [BlockSnapping.Guide] = []
    @State private var hoveredID: String?
    @State private var isDropTargeted = false

    private static let space = "blockEditor"
    private static let snapDistance: CGFloat = 6
    private static let clickTolerance: CGFloat = 2
    private static let handleSize: CGFloat = 8
    /// Smallest block size in slide pixels.
    private static let minimumPixels: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selection = nil
                        onActivate()
                    }
                ForEach(blocks) { block in
                    outline(for: block, in: size)
                }
                if let block = blocks.first(where: { $0.id == selection }) {
                    handles(for: block, in: size)
                }
                guideLines(in: size)
                if isDropTargeted {
                    Rectangle()
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(.named(Self.space))
            .dropDestination(for: String.self) { items, location in
                guard let typeID = items.compactMap(BlockPalette.blockType(fromDropped:)).first,
                    size.width > 0, size.height > 0
                else { return false }
                onDrop(typeID, CGPoint(x: location.x / size.width * 100, y: location.y / size.height * 100))
                return true
            } isTargeted: {
                isDropTargeted = $0
            }
        }
    }

    private func displayedFrame(_ block: Block) -> BlockFrame {
        preview?.id == block.id ? preview?.frame ?? block.frame : block.frame
    }

    // MARK: - Outlines and moving

    private func outline(for block: Block, in size: CGSize) -> some View {
        let rect = displayedFrame(block).rect(in: size)
        let selected = block.id == selection
        let hovered = block.id == hoveredID
        return Rectangle()
            .strokeBorder(
                selected || hovered ? Color.accentColor : Color.white.opacity(0.55),
                style: StrokeStyle(lineWidth: selected ? 2 : 1, dash: selected || hovered ? [] : [4, 3])
            )
            .shadow(color: .black.opacity(0.6), radius: 0.5)
            .contentShape(Rectangle())
            .frame(width: max(rect.width, 6), height: max(rect.height, 6))
            .position(x: rect.midX, y: rect.midY)
            .onHover { inside in
                if inside {
                    hoveredID = block.id
                } else if hoveredID == block.id {
                    hoveredID = nil
                }
            }
            .gesture(moveGesture(for: block, in: size))
            .help(BlockRegistry.type(block.type)?.title ?? block.type)
    }

    private func moveGesture(for block: Block, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if dragOrigin == nil {
                    dragOrigin = block.frame
                    selection = block.id
                    onActivate()
                }
                // A click selects only; without this, snapping could shift a block that was merely clicked.
                guard let origin = dragOrigin, size.width > 0, size.height > 0,
                    hypot(value.translation.width, value.translation.height) >= Self.clickTolerance
                else {
                    preview = nil
                    guides = []
                    return
                }
                let moved = origin.offsetBy(
                    dx: value.translation.width / size.width * 100, dy: value.translation.height / size.height * 100)
                let (frame, newGuides) =
                    snappingEnabled ? snapping(excluding: block.id, in: size).move(moved) : (moved, [])
                guides = newGuides
                preview = BlockPreview(id: block.id, frame: frame)
            }
            .onEnded { _ in
                finishGesture(for: block.id, actionName: "Baustein verschieben")
            }
    }

    // MARK: - Resizing

    private func handles(for block: Block, in size: CGSize) -> some View {
        let rect = displayedFrame(block).rect(in: size)
        return ForEach(ResizeHandle.allCases, id: \.self) { handle in
            Rectangle()
                .fill(.white)
                .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 1))
                .frame(width: Self.handleSize, height: Self.handleSize)
                // A larger invisible hit area than the drawn square.
                .frame(width: Self.handleSize * 2, height: Self.handleSize * 2)
                .contentShape(Rectangle())
                .position(
                    x: rect.minX + rect.width * handle.anchor.x,
                    y: rect.minY + rect.height * handle.anchor.y
                )
                .pointerStyle(.frameResize(position: handle.pointerPosition))
                .gesture(resizeGesture(for: block, handle: handle, in: size))
        }
    }

    private func resizeGesture(for block: Block, handle: ResizeHandle, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if dragOrigin == nil { dragOrigin = block.frame }
                guard let origin = dragOrigin, size.width > 0, size.height > 0 else { return }
                let minimum = BlockFrame(
                    x: 0, y: 0, w: Self.minimumPixels / BlockFrame.slideSize.width * 100,
                    h: Self.minimumPixels / BlockFrame.slideSize.height * 100)
                let resized = handle.resize(
                    origin, dx: value.translation.width / size.width * 100,
                    dy: value.translation.height / size.height * 100, minimum: minimum)
                var (frame, newGuides) =
                    snappingEnabled
                    ? snapping(excluding: block.id, in: size).resize(resized, handle: handle) : (resized, [])
                if frame.w < minimum.w || frame.h < minimum.h {
                    frame = resized
                    newGuides = []
                }
                guides = newGuides
                preview = BlockPreview(id: block.id, frame: frame)
            }
            .onEnded { _ in
                finishGesture(for: block.id, actionName: "Baustein-Grösse ändern")
            }
    }

    // MARK: - Snapping

    private var snappingEnabled: Bool {
        !NSEvent.modifierFlags.contains(.option)
    }

    private func snapping(excluding id: String, in size: CGSize) -> BlockSnapping {
        BlockSnapping(
            others: blocks.filter { $0.id != id }.map(\.frame),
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

    private func finishGesture(for id: String, actionName: String) {
        if let preview, preview.id == id, preview.frame != dragOrigin {
            onCommit(id, preview.frame, actionName)
        }
        preview = nil
        dragOrigin = nil
        guides = []
    }
}
