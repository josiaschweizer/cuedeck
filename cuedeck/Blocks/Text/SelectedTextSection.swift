import SwiftUI

/// Bold, italic, color and bullets for the selected part of a text.
struct SelectedTextSection: View {
    let session: TextEditingSession

    var body: some View {
        Section(session.hasSelectedText ? "Markierter Text" : "Weiterschreiben mit") {
            HStack {
                toggle("Fett", "bold", isOn: session.style.isBold) { session.textView?.toggleBold() }
                    .help("⌘B")
                toggle("Kursiv", "italic", isOn: session.style.isItalic) { session.textView?.toggleItalic() }
                    .help("⌘I")
                toggle("Aufzählung", "list.bullet", isOn: session.isBullet) { session.textView?.toggleBullets() }
                    .help("Oder «- » am Zeilenanfang tippen")
                Spacer()
                if session.style.color != nil {
                    Button("Farbe entfernen") { session.textView?.setStyle { $0.color = nil } }
                }
            }
            DeferredColorPicker(title: "Farbe", hex: session.style.color, fallback: blockColor) { hex in
                session.textView?.setStyle { $0.color = hex }
            }
        }
    }

    private var blockColor: Color {
        session.textView?.style.color.flatMap(Color.init(hex:)) ?? .white
    }

    private func toggle(
        _ title: String, _ symbol: String, isOn: Bool, action: @escaping () -> Void
    ) -> some View {
        Toggle(title, systemImage: symbol, isOn: Binding(get: { isOn }, set: { _ in action() }))
            .toggleStyle(.button)
            .labelStyle(.iconOnly)
    }
}
