import Foundation

/// Brings newly exported pictures into a presentation. Notes, blocks and hidden flags stay with their slides.
nonisolated struct SlideUpdate {
    /// By slide number.
    private let files: [Int: SlideFile]

    init(files: [SlideFile]) {
        let numbers = files.compactMap(\.number)
        let isNumbered = numbers.count == files.count && Set(numbers).count == numbers.count && !numbers.contains(0)
        self.files = Dictionary(
            uniqueKeysWithValues: files.enumerated().map { (isNumbered ? $1.number ?? 0 : $0 + 1, $1) })
    }

    /// Picture N goes to slide N; higher numbers become new slides.
    func apply(to document: inout CuedeckDocument) throws -> [String] {
        let count = document.project.slides.count
        let numbers = files.keys.sorted()
        let added = numbers.filter { $0 > count }
        guard added.isEmpty || added == Array(count + 1...count + added.count) else {
            throw AssistantError("The pictures leave a gap after slide \(count): \(Self.list(added)).")
        }
        for number in numbers {
            guard let file = files[number] else { continue }
            if number <= count {
                document.replacePicture(at: number - 1, with: file)
            } else {
                document.append(file)
            }
        }
        var report = ["Replaced \(numbers.count - added.count) pictures, added \(added.count) slides."]
        let untouched = (1...max(count, 1)).filter { $0 <= count && files[$0] == nil }
        if !untouched.isEmpty { report.append("Slides without a new picture: \(Self.list(untouched))") }
        return report
    }

    /// Finds slides by their Figma id, so they keep notes and blocks when slides were added or moved in Figma.
    /// `figmaIDs` lists all slides of the Figma file in order.
    func apply(to document: inout CuedeckDocument, figmaIDs: [String], removeMissing: Bool) throws -> [String] {
        guard Set(figmaIDs).count == figmaIDs.count else { throw AssistantError("figmaIds contains an id twice.") }
        if let highest = files.keys.max(), highest > figmaIDs.count {
            throw AssistantError("There is a picture for slide \(highest), but only \(figmaIDs.count) figmaIds.")
        }
        var report: [String] = []
        if document.project.slides.allSatisfy({ $0.figmaId == nil }) {
            // The first time, only the position tells which slide is which.
            let count = document.project.slides.count
            for (index, id) in zip(document.project.slides.indices, figmaIDs) {
                document.project.slides[index].figmaId = id
            }
            if count > 0, count != figmaIDs.count {
                report.append(
                    "First link with Figma: slides were matched by position, but there were \(count) here and "
                        + "\(figmaIDs.count) in Figma. Check notes and blocks.")
            }
        }

        var added: [Int] = []
        var untouched: [Int] = []
        for (index, id) in figmaIDs.enumerated() {
            let position = document.project.slides.firstIndex { $0.figmaId == id }
            switch (position, files[index + 1]) {
            case (let position?, let file?): document.replacePicture(at: position, with: file)
            case (nil, let file?):
                document.append(file)
                document.project.slides[document.project.slides.count - 1].figmaId = id
                added.append(index + 1)
            case (_?, nil): untouched.append(index + 1)
            case (nil, nil): throw AssistantError("Slide \(index + 1) is new and needs a picture.")
            }
        }

        let current = document.project.slides
        let byID = Dictionary(
            current.compactMap { slide in slide.figmaId.map { ($0, slide) } }, uniquingKeysWith: { first, _ in first })
        var arranged = figmaIDs.compactMap { byID[$0] }
        // Everything else stays behind the slide it followed.
        let known = Set(arranged.map(\.id))
        var missing: [String] = []
        for (index, slide) in current.enumerated() where !known.contains(slide.id) {
            if slide.figmaId != nil, removeMissing {
                document.assets[slide.file] = nil
                continue
            }
            let previous = index > 0 ? arranged.firstIndex { $0.id == current[index - 1].id } : nil
            arranged.insert(slide, at: previous.map { $0 + 1 } ?? (index == 0 ? 0 : arranged.count))
            if slide.figmaId != nil { missing.append(slide.id) }
        }
        document.project.slides = arranged
        let replaced = files.count - added.count
        report.insert("Replaced \(replaced) pictures, added \(added.count) slides: \(Self.list(added))", at: 0)
        if !untouched.isEmpty { report.append("Slides without a new picture: \(Self.list(untouched))") }
        if !missing.isEmpty {
            let numbers = arranged.indices.filter { missing.contains(arranged[$0].id) }.map { $0 + 1 }
            report.append(
                "No longer in Figma, kept: \(Self.list(numbers)). Ask the user before removing them with removeMissing."
            )
        }
        return report
    }

    private static func list(_ numbers: [Int]) -> String {
        numbers.isEmpty ? "none" : numbers.map(String.init).joined(separator: ", ")
    }
}
