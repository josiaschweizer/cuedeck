import SwiftUI

/// Slides with thumbnails on the left: select, reorder by dragging, add, duplicate, delete.
struct SlideListView: View {
    let document: CuedeckDocument
    let results: [String: Double?]
    @Binding var index: Int
    let isEditable: Bool
    let editing: SlideEditing
    let onActivate: () -> Void
    let onReplace: (Int) -> Void

    private var slides: [Slide] { document.project.slides }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List(selection: selectedID) {
                    ForEach(Array(slides.enumerated()), id: \.element.id) { position, slide in
                        row(for: slide, at: position)
                    }
                    .onMove { move(from: $0, to: $1) }
                    .moveDisabled(!isEditable)
                }
                .onDeleteCommand {
                    if isEditable, slides.indices.contains(index) { delete(index) }
                }
                .onChange(of: index) {
                    if slides.indices.contains(index) { proxy.scrollTo(slides[index].id) }
                }
            }
            Divider()
            Button("Neue Folie", systemImage: "plus", action: add)
                .buttonStyle(.borderless)
                .disabled(!isEditable)
                .help("Leere Folie nach der aktuellen einfügen (⇧⌘N)")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
    }

    private var selectedID: Binding<String?> {
        Binding(
            get: { slides.indices.contains(index) ? slides[index].id : nil },
            set: { id in
                guard let position = slides.firstIndex(where: { $0.id == id }) else { return }
                index = position
                onActivate()
            })
    }

    private func row(for slide: Slide, at position: Int) -> some View {
        HStack(spacing: 8) {
            Text("\(position + 1)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 22, alignment: .trailing)
            SlideThumbnail(
                slide: slide, surface: document.surface(of: slide), media: document.assets, results: results,
                slotLabels: document.project.sources.mapValues(\.label)
            )
            .equatable()
            .frame(width: 112)
            .opacity(slide.hidden ? 0.35 : 1)
            .overlay(alignment: .bottomTrailing) {
                if slide.hidden { mark("eye.slash.fill") }
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 0) {
                    if let transition = slide.transition, transition.effect != "none" {
                        mark(transition.effect == "magic" ? "wand.and.stars" : "square.on.square")
                            .help("Übergang: \(transition.title)")
                    }
                    if slide.advanceAfterMs != nil { mark("timer").help("Geht automatisch weiter") }
                }
            }
        }
        .tag(slide.id)
        .help(slide.hidden ? "Ausgeblendet: wird beim Präsentieren übersprungen" : "")
        .contextMenu {
            Group {
                Button("Neue Folie", action: add)
                Button("Folie duplizieren") { index = editing.duplicateSlide(at: position) }
                Button(slide.hidden ? "Folie einblenden" : "Folie ausblenden") {
                    editing.setHidden(!slide.hidden, slide: position)
                }
                Button("Folienbild ersetzen …") { onReplace(position) }
                Divider()
                Button("Folie löschen", role: .destructive) { delete(position) }
            }
            .disabled(!isEditable)
        }
    }

    private func mark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.caption)
            .padding(3)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
            .padding(3)
    }

    private func add() {
        index = editing.addSlide()
        onActivate()
    }

    private func delete(_ position: Int) {
        editing.deleteSlide(at: position)
        if position < index { index -= 1 }
    }

    /// The selected slide stays selected, wherever it goes.
    private func move(from source: IndexSet, to target: Int) {
        let id = slides.indices.contains(index) ? slides[index].id : nil
        editing.moveSlides(from: source, to: target)
        if let position = editing.editor.project.slides.firstIndex(where: { $0.id == id }) { index = position }
    }
}

/// A small slide with its blocks. Only drawn again when something visible changed.
struct SlideThumbnail: View, Equatable {
    let slide: Slide
    let surface: SlideSurface
    let media: [String: Data]
    let results: [String: Double?]
    let slotLabels: [String: String]

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.surface == b.surface && a.slide.blocks == b.slide.blocks
            && a.slide.animations == b.slide.animations && a.results == b.results
            && a.slotLabels == b.slotLabels
    }

    var body: some View {
        // Native: one web view per list row would be too heavy.
        SlideView(data: surface.data, renderer: .native, maxPixels: 320, background: surface.color)
            .overlay { BlockOverlay(blocks: slide.blocks, motion: .final(of: slide), dimsPicture: surface.data != nil) }
            .clipped()
            .environment(\.blockContext, BlockContext(results: results, media: media, slotLabels: slotLabels))
    }
}
