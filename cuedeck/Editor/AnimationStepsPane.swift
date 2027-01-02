import SwiftUI

/// The animation steps of the slide in the order they run, below the slide in place of the notes. Steps that run with
/// the same click stand together.
struct AnimationStepsPane: View {
    let actions: EditorActions

    @FocusState private var isFocused: Bool
    @State private var dropTarget: String?

    private static let dragPrefix = "cuedeck-step:"

    private var state: EditorState { actions.state }
    private var editing: SlideEditing { actions.editing }
    private var steps: [SlideAnimation] { editing.animations }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Schritte auf dieser Folie").font(.caption).foregroundStyle(.secondary)
            if steps.isEmpty {
                Text(
                    state.canEdit
                        ? "Noch keine. Einen Baustein auf der Folie wählen und in der Leiste eine Animation hinzufügen."
                        : "Keine Animationen"
                )
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                strip
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 124)
    }

    private var strip: some View {
        let timeline = editing.timeline
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { position, step in
                        let click = timeline.group(of: step.id)
                        let isFirst = position == 0 || timeline.group(of: steps[position - 1].id) != click
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isFirst ? title(ofClick: click) : " ")
                                .font(.caption2.bold())
                                .foregroundStyle(.purple)
                            card(step, at: position)
                        }
                        .padding(.leading, isFirst && position > 0 ? 12 : 0)
                        .id(step.id)
                    }
                    // Behind the last step.
                    Color.clear
                        .frame(width: 40, height: 50)
                        .dropDestination(for: String.self) { items, _ in _ = drop(items, before: steps.count) }
                }
                .padding(2)
            }
            .onChange(of: state.selection.step) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onDeleteCommand {
            if state.isEditable, let id = state.selection.step { editing.deleteAnimation(id) }
        }
        .onMoveCommand { direction in
            if direction == .left { select(offset: -1) } else if direction == .right { select(offset: 1) }
        }
        .onExitCommand {
            state.selection.ids = []
            state.focusSlide()
        }
    }

    private func card(_ step: SlideAnimation, at position: Int) -> some View {
        let isSelected = state.selection.step == step.id
        return HStack(spacing: 8) {
            Image(systemName: symbol(of: step)).foregroundStyle(.purple).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(name(of: step)).lineLimit(1)
                Text(step.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 50)
        .frame(minWidth: 110, maxWidth: 200, alignment: .leading)
        .background(
            isSelected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.quaternary.opacity(0.6)),
            in: .rect(cornerRadius: 8)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(
                    isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator),
                    lineWidth: isSelected ? 1.5 : state.selection.ids.contains(step.element) ? 1.5 : 0.5)
        }
        .overlay(alignment: .leading) {
            if dropTarget == step.id { Capsule().fill(.tint).frame(width: 3).offset(x: -5) }
        }
        .contentShape(Rectangle())
        .onTapGesture { select(step) }
        .draggable(Self.dragPrefix + step.id)
        .dropDestination(for: String.self) { items, _ in
            drop(items, before: position)
        } isTargeted: { isTargeted in
            if isTargeted { dropTarget = step.id } else if dropTarget == step.id { dropTarget = nil }
        }
        .contextMenu {
            Button("Abspielen") { actions.play(step) }
            Divider()
            Button("Nach vorne schieben") { move(position, to: position - 1) }.disabled(position == 0)
            Button("Nach hinten schieben") { move(position, to: position + 2) }.disabled(position == steps.count - 1)
            Divider()
            Button("Löschen", role: .destructive) { editing.deleteAnimation(step.id) }
        }
        .help("\(trigger(of: step)). Ziehen ändert die Reihenfolge.")
        .accessibilityElement(children: .combine)
        .accessibilityHint(trigger(of: step))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(step) }
    }

    private func select(_ step: SlideAnimation) {
        guard state.isEditable else { return }
        state.stopPreviews()
        state.selection.select(step)
        isFocused = true
    }

    private func select(offset: Int) {
        let position = steps.firstIndex { $0.id == state.selection.step } ?? (offset > 0 ? -1 : steps.count)
        if steps.indices.contains(position + offset) { select(steps[position + offset]) }
    }

    private func move(_ position: Int, to target: Int) {
        guard state.isEditable else { return }
        editing.moveAnimations(from: [position], to: target)
    }

    private func drop(_ items: [String], before target: Int) -> Bool {
        guard let item = items.first, item.hasPrefix(Self.dragPrefix),
            let source = steps.firstIndex(where: { $0.id == item.dropFirst(Self.dragPrefix.count) })
        else { return false }
        move(source, to: target)
        return true
    }

    private func title(ofClick click: Int?) -> String {
        switch click {
        case nil: "Baustein fehlt"
        case 0: "Automatisch"
        case let click?: "Klick \(click)"
        }
    }

    private func trigger(of step: SlideAnimation) -> String {
        SlideAnimation.triggers.first { $0.value == step.trigger }?.title ?? step.trigger
    }

    private func symbol(of step: SlideAnimation) -> String {
        switch step.kind {
        case "out": AnimationPreset.disappear.systemImage
        case "change": AnimationPreset.change.systemImage
        case "emphasis": step.effect == "dim" ? AnimationPreset.dim.systemImage : AnimationPreset.pulse.systemImage
        default: AnimationPreset.appear.systemImage
        }
    }

    private func name(of step: SlideAnimation) -> String {
        guard let block = editing.blocks.first(where: { $0.id == step.element }) else { return "Baustein fehlt" }
        return BlockRegistry.definition(for: block)?.summary(of: block, in: actions.project) ?? block.type
    }
}
