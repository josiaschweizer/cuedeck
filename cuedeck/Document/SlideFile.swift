import Foundation

/// A slide picture to import.
nonisolated struct SlideFile {
    var name: String
    var data: Data
    var format: SlideFormat

    init?(name: String, data: Data) {
        guard let format = SlideFormat(data) else { return nil }
        self.name = name
        self.data = data
        self.format = format
    }

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url) else { return nil }
        self.init(name: url.lastPathComponent, data: data)
    }

    /// The slide number in the file name: 7 for "07.png", "Folie 7.png" and "7@2x.png".
    var number: Int? {
        let base = (name as NSString).deletingPathExtension.replacing(/@\dx$/, with: "")
        return base.matches(of: /\d+/).last.flatMap { Int($0.output) }
    }

    /// Pictures among the files and in the folders, ordered as Finder orders names.
    static func read(_ urls: [URL]) -> [SlideFile] {
        urls.flatMap { url -> [SlideFile] in
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            let files =
                isDirectory
                ? ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [])
                : [url]
            return files.filter(SlideFormat.hasKnownExtension).compactMap(SlideFile.init(url:))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

nonisolated extension CuedeckDocument {
    /// Adds a slide at the end and returns its id.
    @discardableResult
    mutating func append(_ file: SlideFile) -> String {
        let slide = Slide(id: UUID().uuidString, file: freePath(for: file.name))
        assets[slide.file] = file.data
        project.slides.append(slide)
        return slide.id
    }

    /// Swaps only the picture; notes, hidden flag and blocks stay, because they belong to the slide, not the file.
    mutating func replacePicture(at index: Int, with file: SlideFile) {
        let path = project.slides[index].file
        if (path as NSString).pathExtension.lowercased() == file.format.rawValue {
            assets[path] = file.data
        } else {
            assets[path] = nil
            let base = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            project.slides[index].file = freePath(for: "\(base).\(file.format.rawValue)")
            assets[project.slides[index].file] = file.data
        }
    }

    private func freePath(for name: String) -> String {
        var path = "slides/\(name)"
        var suffix = 2
        while assets[path] != nil {
            path = "slides/\(suffix)-\(name)"
            suffix += 1
        }
        return path
    }
}
