import SwiftUI

/// State of one document window that is not part of the presentation.
@Observable
final class EditorState {
    enum Sheet: String, Identifiable {
        case timers, devices, sharing
        var id: Self { self }
    }

    /// What the file dialog is open for.
    enum FilePurpose: Equatable {
        case slides, blocks, newContent, replacedContent
        case slidePicture(Int)
    }

    let windowID = UUID()
    let selection = SlideSelection()
    let preview = AnimationPreview()
    let transitionPreview = TransitionPreview()
    let results = ResultsStore()
    let saving = DocumentSaving()
    let online = OnlineSync()

    var index = 0
    var presentation: PresentationSession?

    var mode = EditorMode.stored {
        didSet {
            guard mode != oldValue else { return }
            EditorMode.stored = mode
            tool = nil
            stopPreviews()
            // A step can only be edited in the animation mode.
            if mode != .animation { selection.select(nil) }
        }
    }
    /// Preset of the block that the next click or drag on the slide creates.
    var tool: String?
    /// The last used preset of each group in the floating bar.
    var lastPresets: [BlockPreset.Group: String] = [:]
    var isSearching = false
    var showsInspector = true
    /// In the design mode; the simple mode always shows them.
    var showsNotes = UserDefaults.standard.bool(forKey: notesKey) {
        didSet { UserDefaults.standard.set(showsNotes, forKey: Self.notesKey) }
    }

    var sheet: Sheet?
    var confirmsResultsReset = false
    var picksFiles = false
    private(set) var filePurpose = FilePurpose.slides
    var isUploading = false
    private(set) var message = ""
    private(set) var problem = ""
    /// Changes whenever the slide should get the keyboard focus.
    private(set) var focusRequests = 0

    private static let notesKey = "showsNotesInDesign"

    /// False for a presentation that was shared for viewing only.
    var canEdit: Bool { online.canEdit }
    /// Blocks are locked while presenting.
    var isEditable: Bool { presentation == nil && canEdit }

    func focusSlide() { focusRequests += 1 }

    func report(_ message: String) {
        self.message = message
        problem = ""
    }

    func fail(_ problem: String) {
        self.problem = problem
        message = ""
    }

    func pickFiles(for purpose: FilePurpose) {
        filePurpose = purpose
        picksFiles = true
    }

    func stopPreviews() {
        preview.stop()
        transitionPreview.stop()
    }
}
