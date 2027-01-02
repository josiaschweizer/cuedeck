import SwiftUI

/// Side panel of the editor: the selected blocks, the project's timers and its source slots.
struct InspectorView: View {
    enum Tab: Hashable {
        case block, animations, timers, sources
    }

    let project: ProjectModel
    let results: [String: Double?]
    let editing: SlideEditing
    let isEditable: Bool
    let selection: SlideSelection
    let preview: AnimationPreview
    let transitionPreview: TransitionPreview
    /// nil if no slide comes before this one.
    let onPreviewTransition: (() -> Void)?
    @Binding var tab: Tab
    let onReplaceContent: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Picker("Bereich", selection: $tab) {
                Text("Baustein").tag(Tab.block)
                Text("Animation").tag(Tab.animations)
                Text("Timer").tag(Tab.timers)
                Text("Geräte").tag(Tab.sources)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)
            Divider()
            switch tab {
            case .block: blockTab
            case .animations:
                if isEditable {
                    AnimationInspector(project: project, editing: editing, selection: selection, preview: preview)
                } else {
                    lockedHint
                }
            case .timers: TimerSettingsView(project: project, results: results, editor: editing.editor)
            case .sources: DeviceSlotsView(project: project, editor: editing.editor)
            }
        }
    }

    private var selected: [Block] { editing.blocks.filter { selection.ids.contains($0.id) } }

    private var lockedHint: some View {
        ContentUnavailableView(
            "Präsentation läuft", systemImage: "play.rectangle",
            description: Text("Bausteine lassen sich nach dem Präsentieren wieder bearbeiten."))
    }

    @ViewBuilder
    private var blockTab: some View {
        if !isEditable {
            lockedHint
        } else if let block = selected.first {
            Form {
                if let mode = selection.mode(for: block.id) { mode.inspector() }
                if selected.count == 1 {
                    BlockInspector(
                        context: BlockInspectorContext(
                            block: block, project: project, editing: editing, selection: selection,
                            onReplaceContent: onReplaceContent)
                    )
                    // A fresh inspector per block, so pending text edits cannot land on the next block.
                    .id(block.id)
                }
                ArrangeSection(blocks: selected, editing: editing, selection: selection)
                BlockListSection(project: project, editing: editing, selection: selection)
            }
            .formStyle(.grouped)
        } else {
            Form {
                SlideSection(editing: editing)
                if let slide = editing.slide {
                    TransitionSection(
                        slide: slide, fadeMs: project.settings.fadeMs, editing: editing, preview: transitionPreview,
                        onPreview: onPreviewTransition
                    )
                    // Fresh fields per slide, so pending text edits cannot land on the next one.
                    .id(slide.id)
                }
                BlockListSection(project: project, editing: editing, selection: selection)
            }
            .formStyle(.grouped)
        }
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
                Text("Diese Folie hat keine Bausteine. Einen aus der Leiste über der Folie hinzufügen.")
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
