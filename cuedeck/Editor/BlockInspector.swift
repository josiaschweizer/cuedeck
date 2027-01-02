import SwiftUI

/// Position and size of the selected block, then the sections of its type. Shown in slide pixels (1920 × 1080) like in
/// Figma and stored in percent.
struct BlockInspector: View {
    let context: BlockInspectorContext

    private static let pixelFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))

    private var block: Block { context.block }

    var body: some View {
        let definition = BlockRegistry.definition(for: block)
        Section(BlockRegistry.title(of: block)) {
            geometry(minimumSize: definition?.minimumSize ?? 1)
        }
        if let definition {
            definition.inspector(context)
        } else {
            Text("Unbekannter Bausteintyp «\(block.type)».").foregroundStyle(.secondary)
        }
    }

    private func geometry(minimumSize: Double) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                pixelField("X", \.x, scale: BlockFrame.slideSize.width)
                pixelField("Y", \.y, scale: BlockFrame.slideSize.height)
            }
            GridRow {
                pixelField("B", \.w, scale: BlockFrame.slideSize.width, minimum: minimumSize)
                pixelField("H", \.h, scale: BlockFrame.slideSize.height, minimum: minimumSize)
            }
        }
    }

    private func pixelField(
        _ title: String, _ keyPath: WritableKeyPath<BlockFrame, Double>, scale: Double, minimum: Double = -10_000
    ) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary).frame(width: 14, alignment: .leading)
            TextField(
                title,
                value: Binding(
                    get: { (block.frame[keyPath: keyPath] * scale / 100 * 10).rounded() / 10 },
                    set: { pixels in
                        context.editing.update([block.id], "Position ändern") {
                            $0.frame[keyPath: keyPath] = max(pixels, minimum) / scale * 100
                        }
                    }),
                format: Self.pixelFormat
            )
            .labelsHidden()
            .multilineTextAlignment(.trailing)
            Text("px").foregroundStyle(.secondary)
        }
    }
}
