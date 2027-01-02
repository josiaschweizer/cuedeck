import Foundation

/// Plays the transition from the slide before in the editor.
@Observable
final class TransitionPreview {
    private(set) var scene: SlideScene?
    private(set) var change: SceneChange?
    @ObservationIgnored private(set) var images: SlideImageCache?
    @ObservationIgnored private var run: Task<Void, Never>?

    /// How long both slides are shown before and after.
    private static let pause = 0.4

    var isRunning: Bool { scene != nil }

    func play(_ document: CuedeckDocument, from earlier: Int, to later: Int) {
        stop()
        let slides = document.project.slides
        let images = SlideImageCache(slides: document.surfaces, pixelWidth: 1920)
        self.images = images
        run = Task { [weak self] in
            for index in [earlier, later] { _ = await images.image(index) }
            guard !Task.isCancelled else { return }
            let from = SlideScene(id: 0, index: earlier, slide: slides[earlier], position: slides[earlier].timeline.end)
            var to = SlideScene(id: 1, index: later, slide: slides[later])
            // Blocks that come in by themselves stay hidden until the end.
            to.motion.position = to.motion.timeline.start(at: .infinity)
            let plan = SlideChange(slides[later].transition, fadeMs: Double(document.project.settings.fadeMs))
            var change = SceneChange(from: from, to: &to, plan)
            self?.change = change
            self?.scene = to
            try? await Task.sleep(for: .seconds(Self.pause))
            guard !Task.isCancelled else { return }
            change.startedAt = SlideMotion.now
            self?.change = change
            try? await Task.sleep(for: .seconds(plan.duration))
            guard !Task.isCancelled else { return }
            self?.change = nil
            try? await Task.sleep(for: .seconds(Self.pause))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        run?.cancel()
        run = nil
        if scene != nil { scene = nil }
        if change != nil { change = nil }
        images?.close()
        images = nil
    }
}
