import Foundation

/// Plays the animations of the current slide in the editor, one click after the other.
@Observable
final class AnimationPreview {
    private(set) var motion: SlideMotion?
    @ObservationIgnored private var run: Task<Void, Never>?

    /// How long the result of each click stays.
    private static let pause = 0.7

    var isRunning: Bool { motion != nil }

    /// Plays all steps, or only the click that a step belongs to.
    func play(_ timeline: SlideTimeline, only step: String? = nil) {
        stop()
        let group = step.flatMap(timeline.group(of:))
        let groups = group.map { $0...$0 } ?? 0...timeline.clicks
        run = Task { [weak self] in
            for group in groups {
                let duration = timeline.duration(of: group)
                let position = SlideTimeline.Position(step: group, startedAt: SlideMotion.now)
                self?.motion = SlideMotion(timeline: timeline, position: position)
                try? await Task.sleep(for: .seconds(duration + (duration > 0 || group > 0 ? Self.pause : 0.3)))
                guard !Task.isCancelled else { return }
            }
            self?.motion = nil
        }
    }

    func stop() {
        run?.cancel()
        run = nil
        if motion != nil { motion = nil }
    }
}
