import SwiftUI

/// The presets of all block types, to click (adds the block in the slide center) or drag onto the slide.
struct BlockPalette: View {
    nonisolated static let dragPrefix = "cuedeck-block:"

    var isEnabled = true
    let onAdd: (String) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(BlockRegistry.presets) { preset in
                // Too narrow a window shows the symbols only.
                ViewThatFits(in: .horizontal) {
                    Label(preset.title, systemImage: preset.systemImage).fixedSize()
                    Image(systemName: preset.systemImage)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(RoundedRectangle(cornerRadius: 6))
                .onTapGesture { if isEnabled { onAdd(preset.id) } }
                .draggable(Self.dragPrefix + preset.id) {
                    Label(preset.title, systemImage: preset.systemImage)
                        .padding(8)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                }
                .help("\(preset.title) hinzufügen: klicken oder auf die Folie ziehen")
            }
            Spacer(minLength: 0)
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    /// The preset of a dropped string, or nil for any other dropped text.
    nonisolated static func preset(fromDropped text: String) -> String? {
        guard text.hasPrefix(dragPrefix) else { return nil }
        return String(text.dropFirst(dragPrefix.count))
    }
}
