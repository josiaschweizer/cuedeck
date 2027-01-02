import SwiftUI

/// Tools, search and modes in a small bar below the slide.
struct FloatingBar: View {
    nonisolated static let dragPrefix = "cuedeck-block:"

    let actions: EditorActions
    let commands: [EditorCommand]

    /// What the slide leaves free for the bar.
    static let space: CGFloat = 64

    private var state: EditorState { actions.state }
    private var isEnabled: Bool { state.isEditable && actions.slide != nil }

    var body: some View {
        // A narrow window shows the modes as a menu.
        ViewThatFits(in: .horizontal) {
            bar(isCompact: false)
            bar(isCompact: true)
        }
    }

    private func bar(isCompact: Bool) -> some View {
        HStack(spacing: 4) {
            if state.canEdit {
                switch state.mode {
                case .simple: tools([.text, .media])
                case .design: tools(BlockPreset.Group.allCases)
                case .animation: animationTools
                }
                separator
            }
            BarButton(
                title: "Suchen und Befehle", systemImage: "magnifyingglass", shortcut: "⌘K",
                action: { state.isSearching = true })
            separator
            if isCompact { modeMenu } else { modeSwitch }
        }
        .padding(6)
        .fixedSize()
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Werkzeuge")
    }

    private var separator: some View {
        Divider().frame(height: 22).padding(.horizontal, 2)
    }

    // MARK: - Tools

    @ViewBuilder
    private func tools(_ groups: [BlockPreset.Group]) -> some View {
        BarButton(
            title: "Auswählen", systemImage: "cursorarrow", shortcut: EditorCommands.selectionKey.text,
            isActive: state.tool == nil && isEnabled, isEnabled: isEnabled
        ) {
            state.tool = nil
            state.focusSlide()
        }
        ForEach(groups, id: \.self) { group in
            let presets = BlockRegistry.presets.filter { $0.group == group }
            if let shown = presets.first(where: { $0.id == state.lastPresets[group] }) ?? presets.first {
                HStack(spacing: 0) {
                    tool(shown)
                    if presets.count > 1 { menu(of: group, presets) }
                }
            }
        }
    }

    private func tool(_ preset: BlockPreset) -> some View {
        BarButton(
            title: preset.title, systemImage: preset.systemImage, shortcut: preset.key?.text,
            hint: preset.needsFile ? "" : "klicken und auf der Folie zeichnen, oder auf die Folie ziehen",
            isActive: state.tool == preset.id, isEnabled: isEnabled
        ) { actions.pickTool(preset.id) }
        .draggable(Self.dragPrefix + preset.id) {
            Label(preset.title, systemImage: preset.systemImage)
                .padding(8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        }
    }

    private func menu(of group: BlockPreset.Group, _ presets: [BlockPreset]) -> some View {
        Menu {
            ForEach(presets) { preset in
                Button(preset.title, systemImage: preset.systemImage) { actions.pickTool(preset.id) }
            }
        } label: {
            BarMenuArrow()
        }
        .barMenu()
        .disabled(!isEnabled)
        .help(group.title)
        .accessibilityLabel(group.title)
    }

    @ViewBuilder
    private var animationTools: some View {
        Menu {
            ForEach(AnimationPreset.allCases) { preset in
                Button(preset.title, systemImage: preset.systemImage) { actions.addAnimation(preset) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                Text("Animation")
            }
            .padding(.horizontal, 8)
            .frame(height: BarButton.size)
            .contentShape(Rectangle())
        }
        .barMenu()
        .disabled(!isEnabled || state.selection.ids.isEmpty)
        .help(
            state.selection.ids.isEmpty
                ? "Zuerst einen Baustein auf der Folie wählen" : "Animation für die gewählten Bausteine")
        ForEach(commands.filter { ["animation.preview", "animation.previewTransition"].contains($0.id) }) { command in
            BarButton(
                title: command.title, systemImage: command.systemImage, isEnabled: command.isEnabled,
                action: command.run)
        }
    }

    // MARK: - Modes

    private var modeSwitch: some View {
        HStack(spacing: 2) {
            ForEach(EditorMode.allCases) { mode in
                BarButton(
                    title: "\(mode.title)", systemImage: mode.systemImage, shortcut: mode.shortcut.text,
                    hint: mode.help, isActive: state.mode == mode, style: .mode
                ) { state.mode = mode }
            }
        }
        .padding(2)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private var modeMenu: some View {
        Menu {
            ForEach(EditorMode.allCases) { mode in
                Button(mode.title, systemImage: mode.systemImage) { state.mode = mode }
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: state.mode.systemImage)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .frame(width: 40, height: BarButton.size)
            .contentShape(Rectangle())
        }
        .barMenu()
        .help("Modus")
        .accessibilityLabel("Modus: \(state.mode.title)")
    }

    /// The preset of a dropped string, or nil for any other dropped text.
    nonisolated static func preset(fromDropped text: String) -> String? {
        guard text.hasPrefix(dragPrefix) else { return nil }
        return String(text.dropFirst(dragPrefix.count))
    }
}

/// A symbol in the floating bar. Not a `Button`, because that could not be dragged onto the slide.
private struct BarButton: View {
    enum Style { case tool, mode }

    static let size: CGFloat = 32

    let title: String
    let systemImage: String
    var shortcut: String?
    var hint = ""
    var isActive = false
    var isEnabled = true
    var style = Style.tool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15))
            .frame(width: Self.size, height: style == .mode ? Self.size - 4 : Self.size)
            .foregroundStyle(isActive ? activeColor : AnyShapeStyle(.primary))
            .background(background, in: .rect(cornerRadius: style == .mode ? 8 : 10))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.35)
            .onHover { isHovering = $0 }
            .onTapGesture { if isEnabled { action() } }
            .help(tooltip)
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { if isEnabled { action() } }
    }

    private var activeColor: AnyShapeStyle { style == .tool ? AnyShapeStyle(.white) : AnyShapeStyle(.tint) }

    private var background: AnyShapeStyle {
        if isActive { return style == .tool ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(0.18)) }
        return isHovering && isEnabled ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)
    }

    private var tooltip: String {
        let name = shortcut.map { "\(title) (\($0))" } ?? title
        return hint.isEmpty ? name : "\(name): \(hint)"
    }
}

private struct BarMenuArrow: View {
    var body: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 14, height: BarButton.size)
            .contentShape(Rectangle())
    }
}

extension View {
    fileprivate func barMenu() -> some View {
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}
