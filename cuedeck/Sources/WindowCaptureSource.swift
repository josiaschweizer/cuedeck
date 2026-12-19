import AVFoundation
import Observation
import ScreenCaptureKit

/// Captures a window (e.g. the macOS AirPlay receiver) via ScreenCaptureKit. Used by the prototype lab;
/// screen blocks use `WindowFeed`.
@Observable
final class WindowCaptureSource: VideoSource {
    var displayName: String
    var state: SourceState = .disconnected
    var message = ""

    let windowID: CGWindowID
    let displayLayer = AVSampleBufferDisplayLayer()
    var layer: CALayer { displayLayer }

    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var sink: FrameSink?

    init(windowID: CGWindowID, name: String) {
        self.windowID = windowID
        self.displayName = name
        displayLayer.videoGravity = .resizeAspectFill
        displayLayer.backgroundColor = CGColor(gray: 0, alpha: 1)
    }

    func setFill(_ fill: Bool) {
        displayLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }

    func start() async {
        state = .connecting
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
                state = .disconnected
                message = "Fenster nicht mehr da."
                return
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let scale = CGFloat(filter.pointPixelScale)
            let config = SCStreamConfiguration()
            config.width = max(2, Int(filter.contentRect.width * scale))
            config.height = max(2, Int(filter.contentRect.height * scale))
            config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
            config.queueDepth = 3
            config.showsCursor = false
            config.pixelFormat = kCVPixelFormatType_32BGRA

            let sink = FrameSink(layer: displayLayer)
            let stream = SCStream(filter: filter, configuration: config, delegate: nil)
            try stream.addStreamOutput(sink, type: .screen, sampleHandlerQueue: sink.queue)
            try await stream.startCapture()
            self.sink = sink
            self.stream = stream
            state = .connected
            message = ""
        } catch {
            state = .disconnected
            message =
                "Aufnahme fehlgeschlagen: \(error.localizedDescription). Ist die Bildschirmaufnahme für Cuedeck erlaubt?"
        }
    }

    func stop() {
        if let stream {
            Task { try? await stream.stopCapture() }
        }
        stream = nil
        sink = nil
        state = .disconnected
    }
}

/// Receives frames on its own queue and hands them straight to the display layer.
nonisolated final class FrameSink: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "ch.josia.cuedeck.window-capture", qos: .userInteractive)
    private let renderer: AVSampleBufferVideoRenderer

    @MainActor init(layer: AVSampleBufferDisplayLayer) {
        renderer = layer.sampleBufferRenderer
    }

    func stream(
        _ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard type == .screen, sampleBuffer.isValid,
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
            let rawStatus = attachments.first?[.status] as? Int,
            SCFrameStatus(rawValue: rawStatus) == .complete
        else { return }

        // Display immediately instead of by timestamp to keep latency minimal.
        if let array = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
            CFArrayGetCount(array) > 0
        {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(array, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        if renderer.status == .failed { renderer.flush() }
        renderer.enqueue(sampleBuffer)
    }
}
