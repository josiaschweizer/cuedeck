import Observation
import SwiftUI

/// The document window that was key last, so the settings window can show and edit that project's keys.
/// The settings window is a window of its own and does not see the document's focused values.
@Observable
final class ActiveDocument {
    static let shared = ActiveDocument()

    private(set) var ownerID: UUID?
    private(set) var title = ""
    /// A copy kept current by the owning `DocumentView`, so views here update when the project changes.
    private(set) var project: ProjectModel?
    @ObservationIgnored private(set) var editor: ProjectEditor?

    private init() {}

    func activate(id: UUID, title: String, editor: ProjectEditor) {
        ownerID = id
        self.title = title
        self.editor = editor
        project = editor.project
    }

    func update(id: UUID, project: ProjectModel) {
        guard id == ownerID else { return }
        self.project = project
    }

    func deactivate(id: UUID) {
        guard id == ownerID else { return }
        ownerID = nil
        title = ""
        editor = nil
        project = nil
    }
}
