import SwiftUI

/// Changes the project of one document. Writing through the document binding makes SwiftUI register an undo step
/// and mark the document as changed, so each `apply` is one entry in Edit › Undo.
struct ProjectEditor {
    let document: Binding<CuedeckDocument>
    let undoManager: UndoManager?
    /// False for a presentation that was shared for viewing only.
    var isEditable = true

    var project: ProjectModel { document.wrappedValue.project }

    func apply(_ actionName: String, _ change: (inout ProjectModel) -> Void) {
        guard isEditable else { return }
        var updated = document.wrappedValue.project
        change(&updated)
        guard updated != document.wrappedValue.project else { return }
        document.wrappedValue.project = updated
        undoManager?.setActionName(actionName)
    }

    func updateBlock(_ id: String, onSlide slideIndex: Int, _ actionName: String, _ change: (inout Block) -> Void) {
        apply(actionName) { project in
            guard project.slides.indices.contains(slideIndex),
                let blockIndex = project.slides[slideIndex].blocks.firstIndex(where: { $0.id == id })
            else { return }
            change(&project.slides[slideIndex].blocks[blockIndex])
        }
    }
}
