import SwiftUI
import UniformTypeIdentifiers

nonisolated extension UTType {
    /// Must match `UTExportedTypeDeclarations` in Cuedeck-Info.plist.
    static let cuedeck = UTType(exportedAs: "ch.josia.cuedeck.project")
}

/// An open presentation. A .cuedeck file is a ZIP archive with the files that `DeckPackage` describes.
nonisolated struct CuedeckDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.cuedeck] }

    var project: ProjectModel
    /// Media and files this app does not know, by path (e.g. "media/<hash>.png"). Media that are no longer used stay
    /// here for undo; only the saved file leaves them out.
    var assets: [String: Data]
    /// Shared by all copies of this value, also those in the undo history.
    var workingCopy: WorkingCopy
    /// The file is in the format with one project.json.
    private(set) var isLegacy = false

    init() {
        project = ProjectModel()
        assets = [:]
        workingCopy = WorkingCopy(source: nil)
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try self.init(archive: data)
    }

    init(archive data: Data) throws {
        let workingCopy = WorkingCopy(source: data)
        let deck = try DeckPackage.read(ZipArchive.read(data), cache: workingCopy.packedMedia)
        project = deck.project
        assets = deck.assets
        isLegacy = deck.isLegacy
        self.workingCopy = workingCopy
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let files = try files()
        let data = try ZipArchive.write(files, reusing: workingCopy.packedMedia)
        workingCopy.willSave(data, files: files)
        return FileWrapper(regularFileWithContents: data)
    }

    func archive() throws -> Data {
        try ZipArchive.write(files(), reusing: workingCopy.packedMedia)
    }

    func files() throws -> [String: Data] {
        // Results live outside the document value (see `ResultsStore`); the journal has the current ones.
        var saved = project
        saved.adoptResults(from: ResultsJournal.load(projectId: project.projectId, fileURL: nil))
        return try DeckPackage.files(of: saved, assets: assets)
    }

    var deck: DeckPackage.Deck { DeckPackage.Deck(project: project, assets: assets) }

    func picture(of slide: Slide) -> Data? {
        slide.picture.flatMap { assets[$0] }
    }

    /// Numbers of slides whose file could not be read.
    var damagedSlideNumbers: [Int] {
        project.slides.indices.filter { project.slides[$0].damagedContent != nil }.map { $0 + 1 }
    }
}
