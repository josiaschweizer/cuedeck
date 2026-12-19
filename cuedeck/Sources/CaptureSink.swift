import AVFoundation

/// Receives capture frames on its own queue and passes them on without touching the main thread.
nonisolated final class CaptureSink: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "ch.josia.cuedeck.usb-frames", qos: .userInteractive)
    private let targets: FeedTargets

    init(targets: FeedTargets) {
        self.targets = targets
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        guard sampleBuffer.isValid else { return }
        targets.send(sampleBuffer)
    }
}
