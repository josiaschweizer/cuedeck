import SwiftUI

/// A color well that writes "#RRGGBB" once the color has stopped changing for a moment. The system color panel
/// reports every intermediate color while dragging; writing each would flood the undo stack.
struct DeferredColorPicker: View {
    let title: String
    let hex: String?
    let fallback: Color
    let onCommit: (String) -> Void

    @State private var color = Color.white
    @State private var pending: Task<Void, Never>?

    var body: some View {
        ColorPicker(title, selection: $color, supportsOpacity: false)
            .onAppear { color = storedColor }
            .onChange(of: hex) { color = storedColor }
            .onChange(of: color) { _, newColor in
                pending?.cancel()
                pending = Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                    let newHex = newColor.hexString
                    if newHex.caseInsensitiveCompare(hex ?? fallback.hexString) != .orderedSame { onCommit(newHex) }
                }
            }
    }

    private var storedColor: Color {
        hex.flatMap(Color.init(hex:)) ?? fallback
    }
}
