import ScreenCaptureKit

/// Receives ScreenCaptureKit frames and reports when the stream stops (e.g. the window was closed).
nonisolated final class WindowFrameOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "ch.josia.cuedeck.window-frames", qos: .userInteractive)
    private let targets: FeedTargets
    private let onStop: @Sendable () -> Void

    init(targets: FeedTargets, onStop: @escaping @Sendable () -> Void) {
        self.targets = targets
        self.onStop = onStop
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // Idle and blank frames carry no new picture.
        guard type == .screen, sampleBuffer.isValid,
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
            let rawStatus = attachments.first?[.status] as? Int,
            SCFrameStatus(rawValue: rawStatus) == .complete
        else { return }
        targets.send(sampleBuffer)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onStop()
    }
}
