import SwiftUI

/// The search that opens out of the floating bar (⌘K): the field stays where the bar was, the results grow upwards.
struct SearchPanel: View {
    let items: [SearchItem]
    let maxHeight: CGFloat
    let onClose: () -> Void

    @State private var text = ""
    @State private var selected = 0
    /// Stays the same while the panel is open.
    @State private var recent = CommandSearch.recent
    @FocusState private var isFocused: Bool

    private static let rowHeight: CGFloat = 34

    var body: some View {
        let results = CommandSearch.find(text, in: items, recent: recent)
        VStack(spacing: 0) {
            if results.isEmpty {
                Text("Nichts gefunden").foregroundStyle(.secondary).frame(height: 60)
            } else {
                list(results)
            }
            Divider()
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Baustein, Befehl, Folie, Timer …", text: $text)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isFocused)
                    .onSubmit { run(results) }
                    .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                        move(press.key == .downArrow ? 1 : -1, in: results)
                        return .handled
                    }
                    .onExitCommand(perform: onClose)
                    .accessibilityLabel("Suchen und Befehle")
                Text("esc").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
        }
        .frame(maxWidth: 560)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .onAppear { isFocused = true }
        .onChange(of: text) { selected = 0 }
    }

    private func list(_ results: [SearchItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { position, item in
                        row(item, isSelected: position == selected)
                            .id(item.id)
                            .onTapGesture {
                                selected = position
                                run(results)
                            }
                    }
                }
                .padding(6)
            }
            .frame(height: min(CGFloat(results.count) * Self.rowHeight + 12, max(maxHeight - 45, 80)))
            .onChange(of: selected) { _, position in
                if results.indices.contains(position) { proxy.scrollTo(results[position].id) }
            }
        }
    }

    private func row(_ item: SearchItem, isSelected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.systemImage).frame(width: 20)
            Text(item.title).lineLimit(1).layoutPriority(1)
            Text(item.subtitle)
                .font(.callout)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let shortcut = item.shortcutText {
                Text(shortcut)
                    .font(.callout)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: Self.rowHeight)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func move(_ delta: Int, in results: [SearchItem]) {
        guard !results.isEmpty else { return }
        selected = (selected + delta + results.count) % results.count
    }

    private func run(_ results: [SearchItem]) {
        guard results.indices.contains(selected) else { return }
        let item = results[selected]
        CommandSearch.remember(item)
        onClose()
        item.run()
    }
}
