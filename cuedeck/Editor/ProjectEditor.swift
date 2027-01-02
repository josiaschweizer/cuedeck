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
        applyToDocument(actionName) { change(&$0.project) }
    }

    /// For changes that also add pictures. Nothing happens if the project stays the same.
    func applyToDocument(_ actionName: String, _ change: (inout CuedeckDocument) -> Void) {
        guard isEditable else { return }
        let old = document.wrappedValue.project
        var updated = document.wrappedValue
        change(&updated)
        guard updated.project != old else { return }
        updated.project.updateBlocks(since: old)
        document.wrappedValue = updated
        undoManager?.setActionName(actionName)
    }

    func updateBlock(_ id: String, onSlide slideIndex: Int, _ actionName: String, _ change: (inout Block) -> Void) {
        guard project.slides.indices.contains(slideIndex) else { return }
        updateBlock(id, onSlideWithID: project.slides[slideIndex].id, actionName, change)
    }

    func updateBlock(
        _ id: String, onSlideWithID slideID: String, _ actionName: String, _ change: (inout Block) -> Void
    ) {
        apply(actionName) { project in
            guard let slide = project.slides.firstIndex(where: { $0.id == slideID }),
                let block = project.slides[slide].blocks.firstIndex(where: { $0.id == id })
            else { return }
            change(&project.slides[slide].blocks[block])
        }
    }

    func removeBlock(_ id: String, onSlideWithID slideID: String, _ actionName: String) {
        apply(actionName) { project in
            guard let slide = project.slides.firstIndex(where: { $0.id == slideID }) else { return }
            project.slides[slide].blocks.removeAll { $0.id == id }
        }
    }
}
