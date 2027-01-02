import SwiftUI
import UniformTypeIdentifiers

/// The current slide with the floating bar below it. Takes the keyboard for the slide.
struct SlideCanvas: View {
    let actions: EditorActions
    let commands: [EditorCommand]

    @FocusState private var isFocused: Bool

    private var state: EditorState { actions.state }
    private var document: CuedeckDocument { actions.document.wrappedValue }
    private static let margin: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                slideArea
                if state.isSearching {
                    // A click next to the search closes it.
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: closeSearch)
                    SearchPanel(
                        items: CommandSearch.items(actions, commands: commands),
                        maxHeight: min(geo.size.height - 24, 420), onClose: closeSearch
                    )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
                } else {
                    FloatingBar(actions: actions, commands: commands)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
            }
            .animation(.snappy(duration: 0.18), value: state.isSearching)
        }
        .onAppear { isFocused = true }
        .onChange(of: state.focusRequests) { isFocused = true }
    }

    private func closeSearch() {
        state.isSearching = false
        state.focusSlide()
    }

    private var slideArea: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if let slide = actions.slide {
                EditableSlideStage(
                    deck: document.surfaces, index: state.index, slide: slide,
                    isEditable: state.isEditable && !state.transitionPreview.isRunning, selection: state.selection,
                    editing: actions.editing, motion: state.preview.motion, tool: state.tool,
                    showsAnimations: state.mode == .animation, onActivate: { isFocused = true },
                    onPlace: { placement in
                        if let tool = state.tool { actions.insert(tool, at: placement) }
                    }
                )
                .overlay {
                    if let scene = state.transitionPreview.scene, let images = state.transitionPreview.images {
                        SceneStage(images: images, scene: scene, change: state.transitionPreview.change)
                    }
                }
                .environment(\.blockContext, blockContext)
                .padding([.horizontal, .top], Self.margin)
                .padding(.bottom, FloatingBar.space)
            } else {
                ContentUnavailableView(
                    "Noch keine Folien", systemImage: "rectangle.stack",
                    description: Text(
                        "Mit «Neue Folie» links selbst gestalten, oder mit ⌘K «Folien importieren» SVG- und "
                            + "PNG-Dateien hinzufügen."))
            }
        }
        .contentShape(Rectangle())
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(phases: [.down, .repeat], action: actions.handleKey)
        .onTapGesture {
            state.selection.ids = []
            state.tool = nil
            isFocused = true
        }
        .onCopyCommand { actions.copySelection() }
        .onCutCommand { actions.copySelection(andDelete: true) }
        .onPasteCommand(of: [.cuedeckElements, .fileURL, .plainText] + BlockRegistry.fileTypes) { _ in actions.paste() }
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            state.selection.ids = Set(actions.editing.blocks.map(\.id))
        }
    }

    private var blockContext: BlockContext {
        BlockContext(
            results: state.results.results, media: document.assets,
            slotLabels: actions.project.sources.mapValues(\.label))
    }
}
