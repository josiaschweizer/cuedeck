import SwiftUI
import UniformTypeIdentifiers

nonisolated extension UTType {
    /// Must match `UTExportedTypeDeclarations` in Cuedeck-Info.plist.
    static let cuedeck = UTType(exportedAs: "ch.josia.cuedeck.project")
}

/// A .cuedeck file is a ZIP archive containing project.json and slides/*.svg or *.png.
nonisolated struct CuedeckDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.cuedeck] }

    var project: ProjectModel
    /// All archive entries except project.json, keyed by path (e.g. "slides/01.svg").
    var assets: [String: Data]

    init() {
        project = ProjectModel()
        assets = [:]
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try self.init(archive: data)
    }

    init(archive data: Data) throws {
        var entries = try ZipArchive.read(data)
        guard let json = entries.removeValue(forKey: "project.json") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        project = try JSONDecoder().decode(ProjectModel.self, from: json)
        assets = entries
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try archive())
    }

    func archive() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Results live outside the document value (see `ResultsStore`); the journal has the current ones.
        var saved = project
        saved.adoptResults(from: ResultsJournal.load(projectId: project.projectId, fileURL: nil))
        var entries = assets
        entries["project.json"] = try encoder.encode(saved)
        return try ZipArchive.write(entries)
    }
}
