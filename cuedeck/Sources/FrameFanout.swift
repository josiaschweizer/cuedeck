import AVFoundation

/// Delivers frames to every display of one source slot (projector, presenter previews, several blocks).
/// Thread-safe because frames arrive on the capture queue.
nonisolated final class FrameFanout: @unchecked Sendable {
    private let lock = NSLock()
    private var renderers: [ObjectIdentifier: AVSampleBufferVideoRenderer] = [:]
    /// Kept so a newly attached display shows a picture at once; capture only delivers frames
    /// when the phone screen changes.
    private var lastFrame: CMSampleBuffer?

    func add(_ renderer: AVSampleBufferVideoRenderer) {
        let frame: CMSampleBuffer? = lock.withLock {
            renderers[ObjectIdentifier(renderer)] = renderer
            return lastFrame
        }
        if let frame { Self.enqueue(frame, into: renderer) }
    }

    func remove(_ renderer: AVSampleBufferVideoRenderer) {
        _ = lock.withLock { renderers.removeValue(forKey: ObjectIdentifier(renderer)) }
    }

    func send(_ frame: CMSampleBuffer) {
        let targets: [AVSampleBufferVideoRenderer] = lock.withLock {
            lastFrame = frame
            return Array(renderers.values)
        }
        for renderer in targets { Self.enqueue(frame, into: renderer) }
    }

    /// Removes the frozen last picture after the source disconnected or the slot switched sources.
    func clear() {
        let targets: [AVSampleBufferVideoRenderer] = lock.withLock {
            lastFrame = nil
            return Array(renderers.values)
        }
        for renderer in targets { renderer.flush(removingDisplayedImage: true, completionHandler: nil) }
    }

    private static func enqueue(_ frame: CMSampleBuffer, into renderer: AVSampleBufferVideoRenderer) {
        // A failed renderer is reset instead of propagating the error; one broken display must not stop the source.
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
        renderer.enqueue(frame)
    }
}
