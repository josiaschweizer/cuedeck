import CryptoKit
import Foundation

/// The shared part of a presentation, with pictures as SHA-256 hashes. Timer results are not part of it: several
/// people rehearse, each with their own times.
nonisolated struct OnlineContent: Codable, Equatable {
    struct SlideEntry: Codable, Equatable {
        var slide: Slide
        var hash: String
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
        self.slides = slides
    }

    init(name: String, document: CuedeckDocument) {
        self.init(
            name: name, project: document.project,
            slides: document.project.slides.map { slide in
                SlideEntry(slide: slide, hash: document.assets[slide.file].map(Self.hash) ?? "")
            })
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// `document` with this content. Results and files that are no slides stay.
    func applied(to document: CuedeckDocument, pictures: [String: Data]) -> CuedeckDocument {
        var result = document
        result.project = project
        result.project.projectId = document.project.projectId
        result.project.results = document.project.results
        result.project.resultsRevision = document.project.resultsRevision
        for slide in document.project.slides { result.assets[slide.file] = nil }
        for entry in slides {
            result.project.slides.append(entry.slide)
            result.assets[entry.slide.file] = pictures[entry.hash]
        }
        return result
    }

    /// Two people may import files with the same name; every slide gets its own path.
    func withUniquePaths() -> OnlineContent {
        var result = self
        var used: Set<String> = []
        for index in result.slides.indices {
            let original = result.slides[index].slide.file
            var path = original
            var suffix = 2
            while !used.insert(path).inserted {
                path = "slides/\(suffix)-\(original.replacingOccurrences(of: "slides/", with: ""))"
                suffix += 1
            }
            result.slides[index].slide.file = path
        }
        return result
    }
}

/// What has to be saved to turn one content into another.
nonisolated struct OnlineChanges {
    struct SlideChange {
        var entry: OnlineContent.SlideEntry
        var position: Int
    }

    /// The top-level fields of project.json that are shared.
    enum Field: CaseIterable {
        case version
        case settings
        case timerGroups
        case timers
        case sources
    }

    var name: String?
    var fields: Set<Field>
    var slides: [SlideChange]
    var removedSlides: [String]

    var isEmpty: Bool { name == nil && fields.isEmpty && slides.isEmpty && removedSlides.isEmpty }
    var changedSlideIDs: Set<String> { Set(slides.map(\.entry.slide.id)) }

    init(from base: OnlineContent, to current: OnlineContent) {
        name = current.name == base.name ? nil : current.name
        fields = Set(Field.allCases.filter { !Self.isEqual($0, base.project, current.project) })
        slides = current.slides.enumerated().compactMap { position, entry in
            let isUnchanged = base.slides.indices.contains(position) && base.slides[position] == entry
            return isUnchanged ? nil : SlideChange(entry: entry, position: position)
        }
        let kept = Set(current.slides.map(\.slide.id))
        removedSlides = base.slides.map(\.slide.id).filter { !kept.contains($0) }
    }

    private static func isEqual(_ field: Field, _ a: ProjectModel, _ b: ProjectModel) -> Bool {
        switch field {
        case .version: a.version == b.version
        case .settings: a.settings == b.settings
        case .timerGroups: a.timerGroups == b.timerGroups
        case .timers: a.timers == b.timers
        case .sources: a.sources == b.sources
        }
    }

    static func copy(_ field: Field, from source: ProjectModel, to target: inout ProjectModel) {
        switch field {
        case .version: target.version = source.version
        case .settings: target.settings = source.settings
        case .timerGroups: target.timerGroups = source.timerGroups
        case .timers: target.timers = source.timers
        case .sources: target.sources = source.sources
        }
    }
}

nonisolated extension OnlineContent {
    /// Brings changes made by others (`base` → `remote`) into this content. Where both changed the same slide or
    /// field, this one stays; saving it afterwards makes the last change win. Same rules as `deck-changes.ts` in the
    /// web version.
    func merging(_ remote: OnlineContent, base: OnlineContent) -> OnlineContent {
        let mine = OnlineChanges(from: base, to: self)
        let theirs = OnlineChanges(from: base, to: remote)
        var project = self.project
        for field in theirs.fields.subtracting(mine.fields) {
            OnlineChanges.copy(field, from: remote.project, to: &project)
        }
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
        return OnlineContent(name: mine.name ?? remote.name, project: project, slides: merged).withUniquePaths()
    }
}

nonisolated extension CuedeckDocument {
    var picturesByHash: [String: Data] {
        Dictionary(
            project.slides.compactMap { assets[$0.file] }.map { (OnlineContent.hash($0), $0) },
            uniquingKeysWith: { first, _ in first })
    }
}
