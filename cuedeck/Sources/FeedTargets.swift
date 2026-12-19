import AVFoundation

/// The slots currently showing one feed.
nonisolated final class FeedTargets: @unchecked Sendable {
    private let lock = NSLock()
    private var fanouts: [FrameFanout] = []

    func set(_ newFanouts: [FrameFanout]) {
        lock.withLock { fanouts = newFanouts }
    }

    func send(_ frame: CMSampleBuffer) {
        // Display immediately instead of by timestamp to keep latency minimal.
        if let array = CMSampleBufferGetSampleAttachmentsArray(frame, createIfNecessary: true),
            CFArrayGetCount(array) > 0
        {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(array, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        for fanout in lock.withLock({ fanouts }) { fanout.send(frame) }
    }

    func clear() {
        for fanout in lock.withLock({ fanouts }) { fanout.clear() }
    }
}
