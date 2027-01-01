import AppKit

/// Looks for mistakes that would only show up while presenting.
struct DeckCheck: Encodable {
    /// Should be fixed.
    private(set) var problems: [String] = []
    /// May be intended.
    private(set) var hints: [String] = []

    init(_ document: CuedeckDocument) {
        let project = document.project
        if project.slides.isEmpty { problems.append("The presentation has no slides.") }
        for (index, slide) in project.slides.enumerated() {
            let place = "Slide \(index + 1)"
            if slide.damagedContent != nil {
                problems.append("\(place): the slide is damaged; its original content is kept in the file.")
            } else if slide.picture != nil {
                checkPicture(document.picture(of: slide), place)
            }
            checkBlocks(of: slide, place, in: project)
        }
        checkTimers(project)
        checkKeys(project)
        let silent = project.slides.indices.filter { project.slides[$0].notes.isEmpty }.map { String($0 + 1) }
        if !silent.isEmpty { hints.append("Slides without notes: \(silent.joined(separator: ", "))") }
    }

    private mutating func checkPicture(_ data: Data?, _ place: String) {
        guard let data else {
            problems.append("\(place): the picture is missing.")
            return
        }
        guard SlideFormat(data) == .png, let size = SlideFormat.size(ofPNG: data) else { return }
        let pixels = "\(Int(size.width)) × \(Int(size.height))"
        if abs(size.width / size.height - 16 / 9) > 0.01 { problems.append("\(place): \(pixels) is not 16:9.") }
        if size.width < 1920 { problems.append("\(place): \(pixels) is too small; export at 2x (3840 × 2160).") }
    }

    private mutating func checkBlocks(of slide: Slide, _ place: String, in project: ProjectModel) {
        if Set(slide.blocks.map(\.id)).count < slide.blocks.count {
            problems.append("\(place): several blocks have the same id.")
        }
        let ids = Set(slide.blocks.map(\.id))
        for step in slide.animations where !ids.contains(step.element) {
            hints.append("\(place): animation \(step.id) refers to a block that does not exist.")
        }
        for block in slide.blocks {
            let name = "\(place), block \(block.id)"
            if (block.w <= 0 || block.h <= 0) && block.type != "line" || block.x < -0.5 || block.y < -0.5
                || block.x + block.w > 100.5
                || block.y + block.h > 100.5
            {
                problems.append("\(name): reaches outside the slide.")
            }
            switch block.type {
            case "timer", "timerResult":
                if block.timer.flatMap({ project.timers[$0] }) == nil {
                    problems.append("\(name): timer \"\(block.timer ?? "")\" does not exist.")
                }
                checkText(of: block, name)
            case "screen":
                if block.source.flatMap({ project.sources[$0] }) == nil {
                    problems.append("\(name): device \"\(block.source ?? "")\" does not exist.")
                }
            case "text", "shape", "line", "image":
                hints.append("\(name): \(block.type) blocks are stored but not drawn yet.")
            default: problems.append("\(name): unknown type \"\(block.type)\".")
            }
        }
    }

    private mutating func checkText(of block: Block, _ name: String) {
        guard let style = block.style, let size = style.size else { return }
        let font = BlockFont.resolve(family: style.font, weight: style.weight, size: size)
        if let family = style.font, !family.isEmpty, font.familyName != family {
            hints.append("\(name): font \"\(family)\" is not installed on this Mac.")
        }
        // Wide enough for times from ten minutes on.
        let text = NSAttributedString(
            string: "00:00", attributes: [.font: font, .kern: size * (style.letterSpacing ?? 0) / 100])
        if text.size().width > block.w / 100 * BlockFrame.slideSize.width + 1 {
            hints.append("\(name): too narrow for times like 10:00, the text would shrink.")
        }
    }

    private mutating func checkTimers(_ project: ProjectModel) {
        let blocks = project.slides.flatMap(\.blocks)
        let shown = Set(blocks.filter { $0.type == "timer" }.compactMap(\.timer))
        let results = Set(blocks.filter { $0.type == "timerResult" }.compactMap(\.timer))
        for (id, timer) in project.timers.sorted(by: { $0.key < $1.key }) {
            let name = "Timer \(id) (\(project.timerTitle(id)))"
            if timer.stopKeys.isEmpty { problems.append("\(name): has no stop key.") }
            if project.timerGroups[timer.group] == nil {
                problems.append("\(name): group \"\(timer.group)\" does not exist, so it cannot start.")
            }
            if !shown.contains(id) {
                hints.append("\(name): \(results.contains(id) ? "only its result is shown" : "is on no slide").")
            }
        }
        for (id, group) in project.timerGroups.sorted(by: { $0.key < $1.key }) {
            guard project.timers.values.contains(where: { $0.group == id }) else {
                hints.append("Group \(id) has no timers.")
                continue
            }
            if group.startKeys.isEmpty { problems.append("Group \(id): has no start key.") }
            if group.resetKeys.isEmpty { hints.append("Group \(id): has no reset key.") }
        }
    }

    private mutating func checkKeys(_ project: ProjectModel) {
        let assignments = KeyAssignments(global: KeyBindingStore.shared.bindings, project: project)
        for (action, keys) in KeyRouter.projectKeys(project) {
            let id = KeyAssignments.id(for: action)
            for key in keys {
                if PresentationKey(parsing: key) == nil {
                    problems.append("\(id): \"\(key)\" is not a key name.")
                }
                let others = assignments.conflicts(for: key, excluding: id)
                if !others.isEmpty {
                    problems.append("\(id): key \"\(key)\" is also used for \(others.joined(separator: ", ")).")
                }
            }
        }
    }
}
