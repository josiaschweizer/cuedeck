import Foundation

/// The files of a presentation, in the .cuedeck archive and in the working folder alike (see docs/FILE-FORMAT.md):
///
/// - presentation.json: everything but the slides, with their order
/// - results.json: timer results
/// - slides/<id>.json: one file per slide
/// - media/: pictures and videos
///
/// Older files have one project.json and pictures in slides/. They are converted while reading.
nonisolated enum DeckPackage {
    static let presentationFile = "presentation.json"
    static let resultsFile = "results.json"
    static let legacyFile = "project.json"
    /// Originals of files that were damaged and have been replaced since.
    static let damagedFolder = "damaged/"

    struct Deck {
        var project: ProjectModel
        /// Everything that is not described by `project`, by path: media and files this app does not know.
        var assets: [String: Data]
        var isLegacy = false
    }

    static func slideFile(_ id: String) -> String { "slides/\(id).json" }

    // MARK: - Writing

    static func files(of project: ProjectModel, assets: [String: Data]) throws -> [String: Data] {
        var project = project
        for (index, id) in SlideID.safe(project.slides.map(\.id)).enumerated() { project.slides[index].id = id }
        var files = assets
        if project.slides.allSatisfy({ $0.damagedContent == nil }),
            !assets.keys.contains(where: { $0.hasPrefix(damagedFolder) })
        {
            let used = try project.slides.reduce(into: MediaPath.references(in: header(of: project))) {
                $0.formUnion(MediaPath.references(in: try JSONValue(encoding: $1)))
            }
            // What a damaged file referred to is unknown, so unused media go only without one.
            files = files.filter { MediaPath.hash(in: $0.key) == nil || used.contains($0.key) }
        }
        for slide in project.slides { files.merge(try slideFiles(slide)) { $1 } }
        files[presentationFile] = try data(header(of: project))
        files[resultsFile] = try data(results(of: project))
        return files
    }

    static func slideFiles(_ slide: Slide) throws -> [String: Data] {
        guard let damaged = slide.damagedContent else { return [slideFile(slide.id): try data(slide)] }
        if slide.isUntouchedDamage { return damaged.isEmpty ? [:] : [slideFile(slide.id): damaged] }
        var files = [slideFile(slide.id): try data(slide)]
        if !damaged.isEmpty { files["\(damagedFolder)\(slide.id).json"] = damaged }
        return files
    }

    static func header(of project: ProjectModel) throws -> JSONValue {
        var shared = project
        shared.slides = []
        var fields = try JSONValue(encoding: shared).objectValue ?? [:]
        fields["results"] = nil
        fields["resultsRevision"] = nil
        fields["slides"] = .array(project.slides.map { .string($0.id) })
        return .object(fields)
    }

    static func results(of project: ProjectModel) -> ResultsFile {
        ResultsFile(
            results: project.results, revision: project.resultsRevision, unknown: project.unknownResultFields)
    }

    /// Readable and always the same for the same value, so files can be compared.
    static func data(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    struct ResultsFile: Codable {
        var results: [String: Double?]
        var revision: Int
        var unknown: UnknownFields

        init(results: [String: Double?], revision: Int, unknown: UnknownFields) {
            self.results = results
            self.revision = revision
            self.unknown = unknown
        }

        init(from decoder: Decoder) throws {
            var fields = try FieldReader(decoder)
            results = fields.take("results") ?? [:]
            revision = fields.take("revision") ?? 0
            unknown = fields.unknown
        }

        func encode(to encoder: Encoder) throws {
            var fields = FieldWriter(encoder, unknown: unknown)
            try fields.put("results", results, default: [:])
            try fields.put("revision", revision, default: 0)
            try fields.finish()
        }
    }

    // MARK: - Reading

    /// A slide that cannot be read becomes an empty one that keeps the original content.
    static func read(_ contents: ZipArchive.Contents, cache: PackedMedia = PackedMedia()) throws -> Deck {
        var files = contents.entries
        for (name, packed) in contents.damaged { files["\(damagedFolder)\(name).raw"] = packed.payload }
        for (name, packed) in contents.packed { cache[name] = packed }

        let decoder = JSONDecoder()
        var deck: Deck
        if let header = files.removeValue(forKey: presentationFile) {
            deck = Deck(project: try readHeader(header, files: &files), assets: [:])
        } else if let legacy = files.removeValue(forKey: legacyFile) {
            deck = Deck(project: try decoder.decode(ProjectModel.self, from: legacy), assets: [:], isLegacy: true)
        } else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for (index, id) in SlideID.safe(deck.project.slides.map(\.id)).enumerated() {
            deck.project.slides[index].id = id
        }
        adoptPictures(of: &deck.project, files: &files, packed: contents.packed, cache: cache)
        deck.assets = files
        return deck
    }

    private static func readHeader(_ data: Data, files: inout [String: Data]) throws -> ProjectModel {
        let decoder = JSONDecoder()
        guard var fields = try decoder.decode(JSONValue.self, from: data).objectValue else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var ids: [String] = []
        if case .array(let order)? = fields["slides"] {
            ids = order.compactMap(\.stringValue)
            fields["slides"] = nil
            let broken = order.filter { $0.stringValue == nil }
            if !broken.isEmpty {
                var unreadable = fields[FieldReader.unreadable]?.objectValue ?? [:]
                unreadable["slides"] = .array(broken)
                fields[FieldReader.unreadable] = .object(unreadable)
            }
        }
        var project = try JSONValue.object(fields).decoded(as: ProjectModel.self)
        project.slides = ids.map { id in
            let content = files[slideFile(id)]
            if let content, var slide = try? decoder.decode(Slide.self, from: content) {
                slide.id = id
                return slide
            }
            var slide = Slide(id: id)
            slide.damagedContent = content ?? Data()
            return slide
        }
        for id in ids { files[slideFile(id)] = nil }
        if let data = files.removeValue(forKey: resultsFile) {
            if let file = try? decoder.decode(ResultsFile.self, from: data) {
                project.results = file.results
                project.resultsRevision = file.revision
                project.unknownResultFields = file.unknown
            } else {
                files["\(damagedFolder)\(resultsFile)"] = data
            }
        }
        return project
    }

    /// Moves slide pictures with any other name to their media path.
    private static func adoptPictures(
        of project: inout ProjectModel, files: inout [String: Data], packed: [String: ZipArchive.Packed],
        cache: PackedMedia
    ) {
        var moved: [String: String] = [:]
        for index in project.slides.indices {
            guard let old = project.slides[index].picture, MediaPath.hash(in: old) == nil else { continue }
            if moved[old] == nil, let data = files[old] {
                let path = MediaPath.path(for: data, ending: ending(of: data, name: old))
                files[path] = data
                cache[path] = packed[old]
                moved[old] = path
            }
            project.slides[index].picture = moved[old] ?? old
        }
        for old in moved.keys { files[old] = nil }
    }

    private static func ending(of data: Data, name: String) -> String {
        if let format = SlideFormat(data) { return format.rawValue }
        let ending = (name as NSString).pathExtension.lowercased()
        return MediaPath.hash(in: "\(MediaPath.folder)\(String(repeating: "0", count: 64)).\(ending)") == nil
            ? "bin" : ending
    }
}
