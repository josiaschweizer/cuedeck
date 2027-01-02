import AppKit

/// A text view whose changes are undo steps of the document, so it has no undo of its own.
class DocumentTextView: NSTextView {
    /// Without its own undo a text view has no undo manager, and ⌘Z would do nothing here. Returning the document's
    /// one as `undoManager` is no way out: the text view would add its own steps to it, which fail once it is gone.
    private var documentUndoManager: UndoManager? {
        (window?.windowController?.document as? NSDocument)?.undoManager ?? window?.undoManager
    }

    @objc func undo(_ sender: Any?) { documentUndoManager?.undo() }
    @objc func redo(_ sender: Any?) { documentUndoManager?.redo() }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        let menuItem = item as? NSMenuItem
        switch item.action {
        case #selector(undo(_:)):
            if let title = documentUndoManager?.undoMenuItemTitle { menuItem?.title = title }
            return documentUndoManager?.canUndo ?? false
        case #selector(redo(_:)):
            if let title = documentUndoManager?.redoMenuItemTitle { menuItem?.title = title }
            return documentUndoManager?.canRedo ?? false
        default: return super.validateUserInterfaceItem(item)
        }
    }
}
