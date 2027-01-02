import SwiftUI

/// Side panel of the editor: what fits the mode and the selection.
struct InspectorView: View {
    let actions: EditorActions

    private var state: EditorState { actions.state }
    private var selection: SlideSelection { state.selection }
    private var editing: SlideEditing { actions.editing }
    private var project: ProjectModel { actions.project }
    private var selected: [Block] { editing.blocks.filter { selection.ids.contains($0.id) } }

    var body: some View {
        if !state.isEditable {
            ContentUnavailableView(
                "Präsentation läuft", systemImage: "play.rectangle",
                description: Text("Bausteine lassen sich nach dem Präsentieren wieder bearbeiten."))
        } else if state.mode == .animation {
            animationInspector
        } else {
            designInspector
        }
    }

    // MARK: - Design

    private var designInspector: some View {
        Form {
            if let block = selected.first {
                if let mode = selection.mode(for: block.id) { mode.inspector() }
                if selected.count == 1 {
                    BlockInspector(
                        context: BlockInspectorContext(
                            block: block, project: project, editing: editing, selection: selection,
                            onReplaceContent: { state.pickFiles(for: .replacedContent) })
                    )
                    // A fresh inspector per block, so pending text edits cannot land on the next block.
                    .id(block.id)
                }
                ArrangeSection(blocks: selected, editing: editing, selection: selection)
                liveSections
            } else {
                SlideSection(editing: editing)
            }
            BlockListSection(project: project, editing: editing, selection: selection)
        }
        .formStyle(.grouped)
    }

    /// Settings of the timers and devices behind the selected blocks.
    @ViewBuilder
    private var liveSections: some View {
        let timers = selected.reduce(into: Set<String>()) { $0.formUnion(BlockRegistry.timers(of: $1)) }
        if !timers.isEmpty {
            TimerSections(project: project, results: state.results.results, editor: editing.editor, only: timers)
            Section { Button("Alle Timer und Gruppen …") { state.sheet = .timers } }
        }
        if selected.contains(where: { !BlockRegistry.sources(of: $0).isEmpty }) {
            Section { Button("Geräte der Präsentation …") { state.sheet = .devices } }
        }
    }

    // MARK: - Animation

    @ViewBuilder
    private var animationInspector: some View {
        if let step = editing.animations.first(where: { $0.id == selection.step }) {
            AnimationStepForm(
                step: step,
                partCount: editing.blocks.first { $0.id == step.element }.map { BlockRegistry.partCount(of: $0) } ?? 1,
                editing: editing, onPlay: { actions.play(step) }
            )
            // Fresh fields per step, so pending text edits cannot land on the next one.
            .id(step.id)
        } else if selected.isEmpty {
            Form {
                if let slide = editing.slide {
                    TransitionSection(
                        slide: slide, fadeMs: project.settings.fadeMs, editing: editing,
                        preview: state.transitionPreview,
                        onPreview: actions.previousSlideIndex == nil ? nil : { actions.toggleTransitionPreview() }
                    )
                    // Fresh fields per slide, so pending text edits cannot land on the next one.
                    .id(slide.id)
                }
            }
            .formStyle(.grouped)
        } else {
            Form {
                Section(selected.count == 1 ? blockTitle : "\(selected.count) Bausteine") {
                    let steps = editing.animations.filter { selection.ids.contains($0.element) }
                    if steps.isEmpty { Text("Noch keine Schritte").foregroundStyle(.secondary) }
                    ForEach(steps) { step in
                        Button {
                            selection.select(step)
                        } label: {
                            LabeledContent(step.title) { Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Schritt bearbeiten")
                    }
                }
                Section("Animation hinzufügen") {
                    ForEach(AnimationPreset.allCases) { preset in
                        Button(preset.title, systemImage: preset.systemImage) { actions.addAnimation(preset) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private var blockTitle: String {
        selected.first.map { BlockRegistry.definition(for: $0)?.summary(of: $0, in: project) ?? $0.type } ?? ""
    }
}

/// Background of a slide without a picture.
private struct SlideSection: View {
    let editing: SlideEditing

    var body: some View {
        if let slide = editing.slide {
            Section("Folie") {
                if slide.picture == nil {
                    DeferredColorPicker(title: "Hintergrund", hex: slide.background?.color, fallback: .black) {
                        editing.setBackground($0)
                    }
                    .id(slide.id)
                } else {
                    Button("Folienbild entfernen", role: .destructive) { editing.removePicture() }
                        .help("Die Folie zeigt danach ihre Hintergrundfarbe. Bausteine bleiben.")
                }
            }
        }
    }
}

/// Order, alignment, opacity, duplicating and deleting.
private struct ArrangeSection: View {
    let blocks: [Block]
    let editing: SlideEditing
    let selection: SlideSelection

    var body: some View {
        Section(blocks.count == 1 ? "Anordnen" : "\(blocks.count) Bausteine") {
            LabeledContent("Ebene") { buttons(BlockArrangement.order) }
            LabeledContent(blocks.count == 1 ? "An der Folie" : "Ausrichten") {
                buttons(BlockArrangement.alignment)
            }
            if blocks.count > 2 { LabeledContent("Verteilen") { buttons(BlockArrangement.spacing) } }
            LabeledContent("Deckkraft") {
                HStack(spacing: 4) {
                    TextField(
                        "Deckkraft",
                        value: Binding(
                            get: { opacity.map { ($0 * 100).rounded() } },
                            set: { percent in
                                guard let percent else { return }
                                let opacity = min(max(percent, 0), 100) / 100
                                editing.update(selection.ids, "Deckkraft ändern") {
                                    $0.opacity = opacity < 1 ? opacity : nil
                                }
                            }),
                        format: .number, prompt: Text("verschieden")
                    )
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    Text("%").foregroundStyle(.secondary)
                }
            }
            HStack {
                Button("Duplizieren") { selection.ids = editing.duplicate(selection.ids) }
                    .help("⌘D")
                Spacer()
                Button("Löschen", role: .destructive) { editing.delete(selection.ids) }
                    .help("⌫")
            }
        }
    }

    /// nil if the blocks differ.
    private var opacity: Double? {
        let values = Set(blocks.map { $0.opacity ?? 1 })
        return values.count == 1 ? values.first : nil
    }

    private func buttons(_ arrangements: [BlockArrangement]) -> some View {
        HStack(spacing: 2) {
            ForEach(arrangements) { arrangement in
                Button(arrangement.title, systemImage: arrangement.systemImage) {
                    editing.arrange(selection.ids, arrangement)
                }
                .help(arrangement.title)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
}

/// All blocks of the slide, the front one first. Also reaches blocks that are covered by others.
private struct BlockListSection: View {
    let project: ProjectModel
    let editing: SlideEditing
    let selection: SlideSelection

    var body: some View {
        Section {
            if editing.blocks.isEmpty {
                Text("Diese Folie hat keine Bausteine. Einen aus der Leiste unter der Folie hinzufügen.")
                    .foregroundStyle(.secondary)
            }
            ForEach(editing.blocks.reversed()) { block in
                let isSelected = selection.ids.contains(block.id)
                Button {
                    if NSEvent.modifierFlags.isDisjoint(with: [.shift, .command]) {
                        selection.ids = [block.id]
                    } else {
                        selection.ids.formSymmetricDifference([block.id])
                    }
                } label: {
                    Label(title(of: block), systemImage: symbol(of: block))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        } header: {
            Text("Bausteine auf dieser Folie (vorderster zuerst)")
        } footer: {
            Text(
                "Auf der Folie: klicken wählt, ⇧-Klick oder ein Rahmen wählt mehrere, Doppelklick bearbeitet Text und "
                    + "Bildausschnitt. ⌥ beim Ziehen schaltet das Einrasten aus, ⇧ behält die Form. Pfeiltasten "
                    + "verschieben um 1 px (⇧ 10 px)."
            )
        }
    }

    private func title(of block: Block) -> String {
        BlockRegistry.definition(for: block)?.summary(of: block, in: project) ?? block.type
    }

    private func symbol(of block: Block) -> String {
        BlockRegistry.definition(for: block)?.preset(for: block).systemImage ?? "square"
    }
}
