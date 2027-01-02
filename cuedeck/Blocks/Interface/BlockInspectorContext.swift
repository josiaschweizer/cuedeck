import Foundation

/// What a type's inspector section works with.
struct BlockInspectorContext {
    let block: Block
    let project: ProjectModel
    let editing: SlideEditing
    let selection: SlideSelection
    /// Lets the user pick a file for `BlockDefinition.replaceContent`.
    let onReplaceContent: () -> Void

    var slideID: String? { editing.slide?.id }

    /// Changes the values at `path`, e.g. ["style"], as one undo step. `change` may also add timers and the like.
    func change(
        _ actionName: String, at path: [String] = [], _ change: (inout PropertyValues, inout ProjectModel) -> Void
    ) {
        editing.editor.apply(actionName) { project in
            guard let slide = project.slides.firstIndex(where: { $0.id == slideID }),
                let index = project.slides[slide].blocks.firstIndex(where: { $0.id == block.id })
            else { return }
            var values = project.slides[slide].blocks[index].properties
            Self.change(&values, at: path[...]) { change(&$0, &project) }
            project.slides[slide].blocks[index].properties = values
        }
    }

    private static func change(
        _ values: inout PropertyValues, at path: ArraySlice<String>, _ change: (inout PropertyValues) -> Void
    ) {
        guard let name = path.first else { return change(&values) }
        var nested = values[name]?.objectValue ?? [:]
        Self.change(&nested, at: path.dropFirst(), change)
        values[name] = .object(nested)
    }
}
