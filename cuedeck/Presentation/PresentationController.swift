import Foundation
import Observation

/// State of a running presentation, shared by the projector and the presenter view.
@Observable
final class PresentationController {
    private(set) var slides: [Slide]
    var fadeMs: Int
    /// The current slide and where its animations are.
    private(set) var scene: SlideScene {
        didSet {
            if scene.index != oldValue.index { prepareMedia() }
            if scene.motion != oldValue.motion { scheduleRest() }
            scheduleAdvance()
        }
    }
    /// The transition that is running, or waiting for the slide's picture.
    private(set) var change: SceneChange? {
        didSet { scheduleAdvance() }
    }
    /// When the presentation goes on by itself.
    private(set) var advancesAt: Date?
    /// Digits typed for "number + Return".
    private(set) var digitBuffer = ""
    let startDate = Date()

    // Window state, set by `PresentationSession`.
    var screenCount = 1
    var projectorVisible = true
    var blackout = false {
        didSet { scheduleAdvance() }
    }
    var swapped = false

    /// What the next press brings.
    struct Upcoming {
        var scene: SlideScene?
        var isSameSlide = false
    }

    @ObservationIgnored private var motionEnd: Task<Void, Never>?
    @ObservationIgnored private var changeStep: Task<Void, Never>?
    @ObservationIgnored private var advance: Task<Void, Never>?
    /// Seconds until the presentation goes on by itself, as long as it does not count.
    @ObservationIgnored private var advanceLeft: Double?
    /// Who goes back wants to stay there.
    @ObservationIgnored private var isReturning = false
    @ObservationIgnored private var digitTimeout: Task<Void, Never>?
    /// Pre-rendered slides for the projector and the presenter view.
    @ObservationIgnored let images: SlideImageCache
    @ObservationIgnored let timers: TimerStore
    @ObservationIgnored let sources: SourceHub
    @ObservationIgnored private(set) var router: KeyRouter
    @ObservationIgnored private var project: ProjectModel
    @ObservationIgnored private var globalBindings: KeyBindings
    @ObservationIgnored private(set) var slotLabels: [String: String]
    private var media: [String: Data]

    init(
        document: CuedeckDocument, results: [String: Double?], startIndex: Int, keyBindings: KeyBindings
    ) {
        let project = document.project
        let slides = project.slides
        self.slides = slides
        self.fadeMs = project.settings.fadeMs
        self.images = SlideImageCache(slides: document.surfaces, pixelWidth: 1920)
        self.timers = TimerStore(timers: project.timers, groups: project.timerGroups, results: results)
        self.sources = SourceHub(slots: project.sources)
        self.project = project
        self.globalBindings = keyBindings
        self.router = KeyRouter(project: project, global: keyBindings)
        self.slotLabels = project.sources.mapValues(\.label)
        self.media = document.assets
        var start = min(max(startIndex, 0), max(slides.count - 1, 0))
        // A hidden start slide falls through to the next visible one.
        if slides.indices.contains(start), slides[start].hidden,
            let visible = Self.firstVisible(in: slides, from: start, step: 1)
                ?? Self.firstVisible(in: slides, from: start, step: -1)
        {
            start = visible
        }
        self.scene = Self.scene(0, of: slides, at: start)
        scene.motion.position = scene.motion.timeline.start(at: SlideMotion.now + Double(fadeMs) / 1000)
        scheduleRest()
        scheduleAdvance()
        prepareMedia()
    }

    var index: Int { scene.index }
    var motion: SlideMotion { scene.motion }
    var count: Int { slides.count }
    var blockContext: BlockContext {
        BlockContext(timers: timers, sources: sources, media: media, slotLabels: slotLabels)
    }
    var current: Slide? { slides.indices.contains(index) ? slides[index] : nil }
    var upcoming: Upcoming {
        let step = motion.position.step
        if step < motion.timeline.clicks {
            return Upcoming(
                scene: Self.scene(-1 - index, of: slides, at: index, SlideTimeline.Position(step: step + 1)),
                isSameSlide: true)
        }
        return Upcoming(scene: nextVisibleIndex.map { Self.scene(-1 - $0, of: slides, at: $0) })
    }
    var nextVisibleIndex: Int? { Self.firstVisible(in: slides, from: index + 1, step: 1) }
    var previousVisibleIndex: Int? { Self.firstVisible(in: slides, from: index - 1, step: -1) }

    /// Slides likely needed after the current change.
    var prefetchIndices: [Int] {
        var result: [Int] = []
        if let nextIndex = nextVisibleIndex {
            result.append(nextIndex)
            if let afterNext = Self.firstVisible(in: slides, from: nextIndex + 1, step: 1) { result.append(afterNext) }
        }
        if let previousIndex = previousVisibleIndex { result.append(previousIndex) }
        return result
    }

    func next() {
        clearDigits()
        goOn()
    }

    private func goOn() {
        isReturning = false
        if change != nil {
            finishChange()
        } else if let position = motion.timeline.next(after: motion.position, at: SlideMotion.now) {
            scene.motion.position = position
        } else if let nextIndex = nextVisibleIndex {
            show(nextIndex, SlideChange(slides[nextIndex].transition, fadeMs: Double(fadeMs)))
        }
    }

    func previous() {
        clearDigits()
        isReturning = true
        if change != nil {
            finishChange()
        } else if let position = motion.timeline.previous(before: motion.position) {
            scene.motion.position = position
        } else if let previousIndex = previousVisibleIndex {
            // This slide leaves the way it came.
            show(previousIndex, SlideChange(current?.transition, fadeMs: Double(fadeMs), isBack: true))
        }
    }

    /// Direct jump, starting with the first step; hidden slides are allowed because they were chosen explicitly.
    func go(to newIndex: Int) {
        guard slides.indices.contains(newIndex) else { return }
        isReturning = false
        show(newIndex, SlideChange(nil, fadeMs: Double(fadeMs)))
    }

    private static func scene(
        _ id: Int, of slides: [Slide], at index: Int, _ position: SlideTimeline.Position = SlideTimeline.Position()
    ) -> SlideScene {
        SlideScene(
            id: id, index: index, slide: slides.indices.contains(index) ? slides[index] : Slide(id: ""),
            position: position)
    }

    // MARK: - Changing slides

    private func show(_ newIndex: Int, _ plan: SlideChange) {
        changeStep?.cancel()
        // While a change waits for its picture, the slide before it is still on stage.
        let from = (change.flatMap { $0.startedAt == nil ? $0.from : nil } ?? scene).atRest
        var new = Self.scene(scene.id + 1, of: slides, at: newIndex)
        let timeline = new.motion.timeline
        // What runs by itself waits for the end of the transition.
        new.motion.position = plan.isBack ? timeline.end : timeline.start(at: .infinity)
        change = SceneChange(from: from, to: &new, plan)
        scene = new
        if images.isReady(newIndex) {
            startChange()
        } else {
            changeStep = Task { [weak self, images] in
                _ = await images.image(newIndex)
                guard !Task.isCancelled else { return }
                self?.startChange()
            }
        }
    }

    private func startChange() {
        guard let change else { return }
        let now = SlideMotion.now
        let duration = change.isHurried ? 0 : change.plan.duration
        if motion.isRunning { scene.motion.position = motion.timeline.start(at: now + duration) }
        guard duration > 0 else {
            self.change = nil
            return
        }
        self.change?.startedAt = now
        changeStep = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.change = nil
        }
    }

    /// For a press during a transition: the new slide is there at once, and what runs by itself begins.
    private func finishChange() {
        guard change?.startedAt != nil else {
            change?.isHurried = true
            return
        }
        changeStep?.cancel()
        if motion.isRunning { scene.motion.position = motion.timeline.start(at: SlideMotion.now) }
        change = nil
    }

    // MARK: - Going on by itself

    /// Stops drawing every frame once the running steps have ended.
    private func scheduleRest() {
        motionEnd?.cancel()
        guard let startedAt = motion.position.startedAt else { return }
        guard startedAt.isFinite else { return }
        let end = startedAt + motion.timeline.duration(of: motion.position.step)
        motionEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(end - SlideMotion.now, 0) + 0.05))
            guard !Task.isCancelled else { return }
            self?.scene.motion.position.startedAt = nil
        }
    }

    /// Counts as soon as everything on the slide has been shown and has ended. A black projector stops the clock.
    private func scheduleAdvance() {
        guard let after = current?.advanceAfterMs, change == nil, !isReturning, !motion.isRunning,
            motion.position.step >= motion.timeline.clicks, nextVisibleIndex != nil
        else {
            stopAdvance()
            advanceLeft = nil
            return
        }
        if blackout {
            advanceLeft = advancesAt.map { max($0.timeIntervalSinceNow, 0) } ?? advanceLeft
            stopAdvance()
        } else if advancesAt == nil {
            let seconds = advanceLeft ?? max(after, 0) / 1000
            advancesAt = Date.now + seconds
            advance = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                self?.goOn()
            }
        }
    }

    private func stopAdvance() {
        advance?.cancel()
        advance = nil
        if advancesAt != nil { advancesAt = nil }
    }

    /// Nothing happens by itself after the presentation has ended.
    func close() {
        for task in [changeStep, motionEnd, advance, digitTimeout] { task?.cancel() }
        images.close()
    }

    // MARK: - Jumping by number

    func typeDigit(_ digit: Int) {
        guard digitBuffer.count < 4 else { return }
        digitBuffer.append(String(digit))
        digitTimeout?.cancel()
        digitTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.digitBuffer = ""
        }
    }

    /// Jumps to the typed slide number (1-based, as in the slide list).
    func confirmDigits() {
        defer { clearDigits() }
        guard let number = Int(digitBuffer) else { return }
        go(to: number - 1)
    }

    /// Returns true if typed digits were discarded.
    @discardableResult
    func clearDigits() -> Bool {
        digitTimeout?.cancel()
        digitTimeout = nil
        guard !digitBuffer.isEmpty else { return false }
        digitBuffer = ""
        return true
    }

    /// Takes over slide changes from the document (e.g. notes) without losing the current index.
    func replaceSlides(of document: CuedeckDocument) {
        let shown = current
        slides = document.project.slides
        media = document.assets
        images.update(slides: document.surfaces)
        defer { scheduleAdvance() }
        let index = min(index, max(slides.count - 1, 0))
        guard index != scene.index || current?.blocks != shown?.blocks || current?.animations != shown?.animations
        else { return }
        changeStep?.cancel()
        change = nil
        var new = Self.scene(scene.id, of: slides, at: index)
        new.motion.position.step = min(motion.position.step, new.motion.timeline.clicks)
        scene = new
    }

    /// Lets the blocks of this slide and its neighbors load what they need, so that a change does not have to wait for them.
    private func prepareMedia() {
        let blocks = ([index] + prefetchIndices).filter(slides.indices.contains).flatMap { slides[$0].blocks }
        for block in blocks { BlockRegistry.definition(for: block)?.prepare(block, media: media) }
    }

    /// Takes over timer definitions and key bindings edited while presenting. Source slots stay as they were, so
    /// running captures are not torn down. Results come separately (`TimerStore.replaceResults`).
    func replaceProject(_ project: ProjectModel) {
        timers.update(timers: project.timers, groups: project.timerGroups)
        self.project = project
        router = KeyRouter(project: project, global: globalBindings)
    }

    /// Takes over app-wide key bindings changed in the settings while presenting.
    func replaceKeyBindings(_ bindings: KeyBindings) {
        globalBindings = bindings
        router = KeyRouter(project: project, global: bindings)
    }

    /// Resuming is limited to the slide that shows the timer: elsewhere the stop key is a digit again, so typing
    /// "32" + return after the race does not restart the timer bound to "2".
    private func currentShows(_ timer: String) -> Bool {
        current?.blocks.contains {
            BlockRegistry.definition(for: $0)?.controlledTimers(of: $0).contains(timer) == true
        } ?? false
    }

    /// Whether a project key's action makes sense right now; otherwise the key falls back to its app-wide
    /// meaning (see `KeyRouter`).
    func canPerform(_ action: PresentationAction) -> Bool {
        switch action {
        case .startGroup(let group): timers.isIdle(group: group)
        case .toggleTimer(let timer): timers.isRunning(timer) || (timers.isStopped(timer) && currentShows(timer))
        case .resetGroup(let group): timers.isActive(group: group)
        case .switchSource(let slot): (sources.slots[slot]?.sources.count ?? 0) > 1
        default: true
        }
    }

    private static func firstVisible(in slides: [Slide], from start: Int, step: Int) -> Int? {
        var i = start
        while slides.indices.contains(i) {
            if !slides[i].hidden { return i }
            i += step
        }
        return nil
    }
}
