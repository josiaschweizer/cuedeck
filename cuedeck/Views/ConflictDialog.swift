import SwiftUI

/// Asks which state to go on with when the file was changed elsewhere while unsaved changes were waiting here.
struct ConflictDialog: ViewModifier {
    let saving: DocumentSaving
    @Binding var document: CuedeckDocument

    func body(content: Content) -> some View {
        content.alert(
            "Es gibt zwei Stände dieser Präsentation",
            // Every button ends the conflict itself; SwiftUI may reset the binding before it runs the button's action.
            isPresented: Binding(get: { saving.conflict != nil }, set: { _ in })
        ) {
            Button("Stand der Datei behalten") { saving.resolve(usingWorkingCopy: false, document: $document) }
            Button("Ungesicherte Änderungen verwenden") {
                saving.resolve(usingWorkingCopy: true, document: $document)
            }
            Button("Später entscheiden", role: .cancel) { saving.postponeConflict() }
        } message: {
            Text(
                """
                Cuedeck wurde unerwartet beendet, bevor die letzten Änderungen in der Datei waren. Seither wurde die \
                Datei geändert. Der andere Stand bleibt als Sicherung erhalten (Präsentation › Sicherungen zeigen).
                """)
        }
    }
}
