import SwiftUI

/// Speaker notes below the slide. Dragging the line above them changes their height, which stays the same for all
/// presentations on this Mac.
struct NotesPane: View {
    let slide: Slide?
    let isEditable: Bool
    /// Height of the whole column, so the slide never disappears.
    let availableHeight: CGFloat
    let onChange: (_ slideID: String, _ notes: String) -> Void

    @AppStorage("notesHeight") private var storedHeight = Self.defaultHeight
    @State private var heightAtDragStart: Double?
    @State private var isHovering = false

    private static let defaultHeight = 130.0
    private static let minHeight = 70.0
    private static let minSlideHeight = 260.0

    private var maxHeight: Double { max(Self.minHeight, availableHeight - Self.minSlideHeight) }
    /// Can be lower than the stored height when the window is small.
    private var height: Double { min(max(storedHeight, Self.minHeight), maxHeight) }

    var body: some View {
        VStack(spacing: 0) {
            divider
            VStack(alignment: .leading, spacing: 4) {
                Text("Notizen").font(.caption).foregroundStyle(.secondary)
                if let slide {
                    NotesTextView(slideID: slide.id, text: slide.notes, isEditable: isEditable, onChange: onChange)
                        .overlay(alignment: .topLeading) {
                            if slide.notes.isEmpty {
                                Text(isEditable ? "Sprechernotizen zu dieser Folie …" : "Keine Notizen")
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .frame(height: height)
    }

    private var divider: some View {
        ZStack(alignment: .top) {
            Color.clear
            Rectangle()
                .fill(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator))
                .frame(height: isActive ? 2 : 1)
            Capsule()
                .fill(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .frame(width: 36, height: 4)
                .padding(.top, 3)
        }
        .frame(height: 10)
        .contentShape(Rectangle())
        .pointerStyle(.rowResize)
        .onHover { isHovering = $0 }
        .gesture(
            // Global, because the line itself moves while it is dragged.
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let start = heightAtDragStart ?? height
                    heightAtDragStart = start
                    storedHeight = min(max(start - drag.translation.height, Self.minHeight), maxHeight).rounded()
                }
                .onEnded { _ in heightAtDragStart = nil }
        )
        .simultaneousGesture(TapGesture(count: 2).onEnded { storedHeight = Self.defaultHeight })
        .help("Ziehen ändert die Grösse der Notizen, Doppelklick setzt sie zurück")
        .accessibilityElement()
        .accessibilityLabel("Grösse der Notizen")
        .accessibilityAdjustableAction { direction in
            storedHeight = min(max(height + (direction == .increment ? 20 : -20), Self.minHeight), maxHeight)
        }
    }

    private var isActive: Bool { isHovering || heightAtDragStart != nil }
}
