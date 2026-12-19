import Foundation
import Observation

/// State of a running presentation, shared by the projector and the presenter view.
@Observable
final class PresentationController {
    var slides: [Slide]
    var assets: [String: Data]
    var fadeMs: Int
    private(set) var index: Int
    /// Digits typed for "number + Return".
    private(set) var digitBuffer = ""
    let startDate = Date()

    // Window state, set by `PresentationSession`.
    var screenCount = 1
    var projectorVisible = true
    var blackout = false
    var swapped = false

    @ObservationIgnored private var digitTimeout: Task<Void, Never>?
    /// Pre-rendered slides for the projector and the presenter view.
    @ObservationIgnored let images: SlideImageCache
    @ObservationIgnored let timers: TimerStore
    @ObservationIgnored let sources: SourceHub
    @ObservationIgnored private(set) var router: KeyRouter
    @ObservationIgnored private var project: ProjectModel
    @ObservationIgnored private var globalBindings: KeyBindings
    @ObservationIgnored private(set) var slotLabels: [String: String]

    init(
        project: ProjectModel, results: [String: Double?], assets: [String: Data], startIndex: Int,
        keyBindings: KeyBindings
    ) {
        let slides = project.slides
        self.slides = slides
        self.assets = assets
        self.fadeMs = project.settings.fadeMs
        self.index = 0
        self.images = SlideImageCache(slides: slides.map { assets[$0.file] }, pixelWidth: 1920)
        self.timers = TimerStore(timers: project.timers, groups: project.timerGroups, results: results)
        self.sources = SourceHub(slots: project.sources)
        self.project = project
        self.globalBindings = keyBindings
        self.router = KeyRouter(project: project, global: keyBindings)
        self.slotLabels = project.sources.mapValues(\.label)
        let start = min(max(startIndex, 0), max(slides.count - 1, 0))
        // A hidden start slide falls through to the next visible one.
        if slides.indices.contains(start), slides[start].hidden,
            let visible = Self.firstVisible(in: slides, from: start, step: 1)
                ?? Self.firstVisible(in: slides, from: start, step: -1)
        {
            index = visible
        } else {
            index = start
        }
    }

    var count: Int { slides.count }
    var blockContext: BlockContext { BlockContext(timers: timers, sources: sources, slotLabels: slotLabels) }
    var current: Slide? { slides.indices.contains(index) ? slides[index] : nil }
    var nextSlide: Slide? { nextVisibleIndex.map { slides[$0] } }
    var nextVisibleIndex: Int? { Self.firstVisible(in: slides, from: index + 1, step: 1) }
    var previousVisibleIndex: Int? { Self.firstVisible(in: slides, from: index - 1, step: -1) }

    var deck: [Data?] { slides.map { assets[$0.file] } }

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
        if let nextIndex = nextVisibleIndex { index = nextIndex }
    }

    func previous() {
        clearDigits()
        if let previousIndex = previousVisibleIndex { index = previousIndex }
    }

    /// Direct jump; hidden slides are allowed because they were chosen explicitly.
    func go(to newIndex: Int) {
        guard slides.indices.contains(newIndex) else { return }
        index = newIndex
    }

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
    func replaceSlides(_ newSlides: [Slide], assets newAssets: [String: Data]) {
        slides = newSlides
        assets = newAssets
        images.update(slides: deck)
        if !slides.indices.contains(index) { index = max(slides.count - 1, 0) }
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
        current?.blocks.contains { $0.type == "timer" && $0.timer == timer } ?? false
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
