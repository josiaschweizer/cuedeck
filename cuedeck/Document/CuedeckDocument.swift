//
//  CuedeckDocument.swift
//  cuedeck
//
//  Eine .cuedeck-Datei ist ein ZIP-Archiv mit project.json und slides/*.svg.
//

import SwiftUI
import UniformTypeIdentifiers

nonisolated extension UTType {
    /// Muss mit UTExportedTypeDeclarations in Cuedeck-Info.plist übereinstimmen.
    static let cuedeck = UTType(exportedAs: "ch.josia.cuedeck.project")
}

nonisolated struct CuedeckDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.cuedeck] }

    var project: ProjectModel
    /// Alle Dateien im Archiv ausser project.json, Schlüssel ist der Pfad (z. B. "slides/01.svg").
    var assets: [String: Data]

    init() {
        project = ProjectModel()
        assets = [:]
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var entries = try ZipArchive.read(data)
        guard let json = entries.removeValue(forKey: "project.json") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        project = try JSONDecoder().decode(ProjectModel.self, from: json)
        assets = entries
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var entries = assets
        entries["project.json"] = try encoder.encode(project)
        return FileWrapper(regularFileWithContents: try ZipArchive.write(entries))
    }
}
