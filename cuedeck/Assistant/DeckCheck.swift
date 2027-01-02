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
        /// The last slide that is not skipped.
        var previous: Slide?
        for (index, slide) in project.slides.enumerated() {
            let place = "Slide \(index + 1)"
            if slide.damagedContent != nil {
                problems.append("\(place): the slide is damaged; its original content is kept in the file.")
            } else if slide.picture != nil {
                checkPicture(document.picture(of: slide), place)
            }
            checkBlocks(of: slide, place, in: document)
            let transition = TransitionCheck(slide, previous: previous)
            problems += transition.problems.map { "\(place), \($0)" }
            hints += transition.hints.map { "\(place), \($0)" }
            if !slide.hidden { previous = slide }
        }
        if previous?.advanceAfterMs != nil {
            hints.append("The last slide has advanceAfterMs, but nothing follows.")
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

    private mutating func checkBlocks(of slide: Slide, _ place: String, in document: CuedeckDocument) {
        if Set(slide.blocks.map(\.id)).count < slide.blocks.count {
            problems.append("\(place): several blocks have the same id.")
        }
        let animations = AnimationCheck(slide)
        problems += animations.problems.map { "\(place), \($0)" }
        hints += animations.hints.map { "\(place), \($0)" }
        for block in slide.blocks {
            let check = BlockCheck(block, in: document)
            problems += check.problems.map { "\(place), block \(block.id): \($0)" }
            hints += check.hints.map { "\(place), block \(block.id): \($0)" }
        }
    }

    private mutating func checkTimers(_ project: ProjectModel) {
        let blocks = project.slides.flatMap(\.blocks)
        let shown = blocks.reduce(into: Set<String>()) {
            $0.formUnion(BlockRegistry.definition(for: $1)?.controlledTimers(of: $1) ?? [])
        }
        let results = blocks.reduce(into: Set<String>()) { $0.formUnion(BlockRegistry.timers(of: $1)) }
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
