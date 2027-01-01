import Foundation

/// The shared part of a presentation, with pictures as SHA-256 hashes. Timer results are not part of it: several
/// people rehearse, each with their own times.
nonisolated struct OnlineContent: Codable, Equatable {
    struct SlideEntry: Codable, Equatable {
        /// Without its picture's path: that follows from the hash, and older copies used other paths.
        private(set) var slide: Slide
        /// nil for a slide without a picture.
        var hash: String?

        init(slide: Slide, hash: String?) {
            self.slide = slide
            self.slide.picture = nil
            self.slide.damagedContent = nil
            self.hash = hash
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                slide: try container.decode(Slide.self, forKey: .slide),
                hash: try container.decodeIfPresent(String.self, forKey: .hash))
        }

        /// Hashes of the picture and of all media in blocks.
        var media: Set<String> {
            Set(MediaPath.references(in: slide).compactMap(MediaPath.hash)).union(hash.map { [$0] } ?? [])
        }
    }

    var name: String
    /// Without slides, results and project id.
    var project: ProjectModel
    var slides: [SlideEntry]

    init(name: String, project: ProjectModel, slides: [SlideEntry]) {
        self.name = name
        self.project = project
        self.project.projectId = ""
        self.project.slides = []
        self.project.results = [:]
        self.project.resultsRevision = 0
        self.project.unknownResultFields = [:]
        self.slides = slides
    }

    init(name: String, document: CuedeckDocument) {
        self.init(
            name: name, project: document.project,
            slides: document.project.slides.map { slide in
                // An empty hash stands for a picture that is missing in the file; saving then reports it.
                SlideEntry(slide: slide, hash: slide.picture.map { MediaPath.hash(in: $0) ?? "" })
            })
    }

    /// Hashes of all media.
    var media: Set<String> {
        let shared = (try? JSONValue(encoding: project)).map(MediaPath.references) ?? []
        return slides.reduce(into: Set(shared.compactMap(MediaPath.hash))) { $0.formUnion($1.media) }
    }

    /// `document` with this content. Results and files that are no media stay.
    func applied(to document: CuedeckDocument, media: [String: Data]) -> CuedeckDocument {
        var result = document
        result.project = project
        result.project.projectId = document.project.projectId
        result.project.results = document.project.results
        result.project.resultsRevision = document.project.resultsRevision
        result.project.unknownResultFields = document.project.unknownResultFields
        for slide in document.project.slides {
            guard let content = slide.damagedContent, !content.isEmpty else { continue }
            result.assets["\(DeckPackage.damagedFolder)\(slide.id).json"] = content
        }
        for entry in slides {
            var slide = entry.slide
            if let hash = entry.hash {
                let path = Self.path(for: hash, data: media[hash])
                slide.picture = path
                result.assets[path] = result.assets[path] ?? media[hash]
            }
            for path in MediaPath.references(in: entry.slide) {
                result.assets[path] = result.assets[path] ?? MediaPath.hash(in: path).flatMap { media[$0] }
            }
            result.project.slides.append(slide)
        }
        for path in (try? JSONValue(encoding: project)).map(MediaPath.references) ?? [] {
            result.assets[path] = result.assets[path] ?? MediaPath.hash(in: path).flatMap { media[$0] }
        }
        return result
    }

    static func path(for hash: String, data: Data?) -> String {
        "\(MediaPath.folder)\(hash).\((data.flatMap { SlideFormat($0) } ?? .svg).rawValue)"
    }
}

/// What has to be saved to turn one content into another.
nonisolated struct OnlineChanges {
    struct SlideChange {
        var entry: OnlineContent.SlideEntry
        var position: Int
    }

    var name: String?
    /// Changed top-level fields of the project, also ones this app does not know; null for a removed one.
    var fields: [String: JSONValue]
    var slides: [SlideChange]
    var removedSlides: [String]
    /// Hashes of media that are not online yet.
    var newMedia: Set<String>

    var isEmpty: Bool { name == nil && fields.isEmpty && slides.isEmpty && removedSlides.isEmpty }
    var changedSlideIDs: Set<String> { Set(slides.map(\.entry.slide.id)) }

    init(from base: OnlineContent, to current: OnlineContent) {
        name = current.name == base.name ? nil : current.name
        let (old, new) = (base.project.sharedFields, current.project.sharedFields)
        fields = new.filter { old[$0.key] != $0.value }
        for name in old.keys where new[name] == nil { fields[name] = .null }
        slides = current.slides.enumerated().compactMap { position, entry in
            let isUnchanged = base.slides.indices.contains(position) && base.slides[position] == entry
            return isUnchanged ? nil : SlideChange(entry: entry, position: position)
        }
        let kept = Set(current.slides.map(\.slide.id))
        removedSlides = base.slides.map(\.slide.id).filter { !kept.contains($0) }
        newMedia = fields.isEmpty && slides.isEmpty ? [] : current.media.subtracting(base.media)
    }
}

nonisolated extension ProjectModel {
    /// Fields that belong to one device or are stored elsewhere.
    private static let localFields = ["projectId", "slides", "results", "resultsRevision"]

    /// The top-level fields that are shared online.
    var sharedFields: [String: JSONValue] {
        let fields = (try? JSONValue(encoding: self))?.objectValue ?? [:]
        return fields.filter { !Self.localFields.contains($0.key) }
    }

    /// Null stands for a field that was removed.
    init(sharedFields: [String: JSONValue]) throws {
        self = try JSONValue.object(sharedFields.filter { $0.value != .null }).decoded()
    }
}

nonisolated extension OnlineContent {
    /// Brings changes made by others (`base` → `remote`) into this content. Where both changed the same slide or
    /// field, this one stays; saving it afterwards makes the last change win. Same rules as `deck-changes.ts` in the
    /// web version.
    func merging(_ remote: OnlineContent, base: OnlineContent) -> OnlineContent {
        let mine = OnlineChanges(from: base, to: self)
        let theirs = OnlineChanges(from: base, to: remote)
        let fields = project.sharedFields.merging(theirs.fields.filter { mine.fields[$0.key] == nil }) { $1 }
        let project = (try? ProjectModel(sharedFields: fields)) ?? self.project
        let own = Dictionary(slides.map { ($0.slide.id, $0) }, uniquingKeysWith: { first, _ in first })
        let removed = Set(mine.removedSlides)
        let changed = mine.changedSlideIDs
        var merged = remote.slides.compactMap { entry -> SlideEntry? in
            let id = entry.slide.id
            if removed.contains(id) { return nil }
            return changed.contains(id) ? own[id] ?? entry : entry
        }
        let known = Set((base.slides + remote.slides).map(\.slide.id))
        merged += slides.filter { !known.contains($0.slide.id) }
        return OnlineContent(name: mine.name ?? remote.name, project: project, slides: merged)
    }
}

nonisolated extension CuedeckDocument {
    var mediaByHash: [String: Data] {
        Dictionary(
            assets.compactMap { path, data in MediaPath.hash(in: path).map { ($0, data) } },
            uniquingKeysWith: { first, _ in first })
    }
}
