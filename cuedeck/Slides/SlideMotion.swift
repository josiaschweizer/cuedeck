import Foundation

/// Where the animations of a shown slide are. `BlockOverlay` draws it, in every window from the same clock.
struct SlideMotion: Equatable {
    var timeline: SlideTimeline
    /// Started at seconds since the reference date.
    var position: SlideTimeline.Position

    static var now: Double { Date.now.timeIntervalSinceReferenceDate }

    var isRunning: Bool { position.startedAt != nil }

    /// A slide after all its animations, as thumbnails and pictures for AI apps show it.
    static func final(of slide: Slide) -> SlideMotion? {
        guard !slide.animations.isEmpty else { return nil }
        let timeline = slide.timeline
        // One step further than presenting goes, so that nothing is dimmed any more.
        return SlideMotion(timeline: timeline, position: SlideTimeline.Position(step: timeline.clicks + 1))
    }

    func looks(at date: Date) -> SlideTimeline.Looks {
        timeline.looks(
            in: position.step, at: position.startedAt.map { date.timeIntervalSinceReferenceDate - $0 } ?? .infinity)
    }
}

extension Slide {
    var timeline: SlideTimeline { SlideTimeline(animations, blocks: blocks, partCount: BlockRegistry.partCount) }
}
