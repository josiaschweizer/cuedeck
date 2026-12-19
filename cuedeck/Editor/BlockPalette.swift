import SwiftUI

/// The block types of the registry, to click (adds the block in the slide center) or drag onto the slide.
struct BlockPalette: View {
    nonisolated static let dragPrefix = "cuedeck-block:"

    var isEnabled = true
    let onAdd: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(BlockRegistry.types) { type in
                Label(type.title, systemImage: type.systemImage)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(RoundedRectangle(cornerRadius: 6))
                    .onTapGesture { if isEnabled { onAdd(type.id) } }
                    .draggable(Self.dragPrefix + type.id) {
                        Label(type.title, systemImage: type.systemImage)
                            .padding(8)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .help("\(type.title) hinzufügen: klicken oder auf die Folie ziehen")
            }
            Spacer()
            Text("Klicken oder auf die Folie ziehen")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    /// The block type of a dropped string, or nil for any other dropped text.
    nonisolated static func blockType(fromDropped text: String) -> String? {
        guard text.hasPrefix(dragPrefix) else { return nil }
        return String(text.dropFirst(dragPrefix.count))
    }
}
