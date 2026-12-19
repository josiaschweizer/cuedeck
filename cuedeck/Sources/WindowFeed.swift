import AVFoundation
import OSLog
import Observation
import ScreenCaptureKit

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "WindowFeed")

/// Captures another app's window (e.g. the AirPlay receiver) via ScreenCaptureKit.
@Observable
final class WindowFeed: LiveFeed {
    let ref: SourceRef
    private(set) var state: SourceState = .disconnected
    private(set) var detail = ""
    @ObservationIgnored let targets = FeedTargets()
    var claimedDeviceID: String? { nil }

    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var output: WindowFrameOutput?
    @ObservationIgnored private var connecting = false

    init(ref: SourceRef) {
        self.ref = ref
    }

    func connect(avoiding claims: DeviceClaims) async {
        guard state == .disconnected, !connecting else { return }
        connecting = true
        defer { connecting = false }
        let match = ref.match.flatMap { $0.isEmpty ? nil : $0 } ?? "AirPlay"
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let window = Self.bestWindow(in: content.windows, matching: match) else {
                detail = "Fenster «\(match)» nicht gefunden"
                return
            }

            state = .connecting
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let scale = CGFloat(filter.pointPixelScale)
            let config = SCStreamConfiguration()
            config.width = max(2, Int(filter.contentRect.width * scale))
            config.height = max(2, Int(filter.contentRect.height * scale))
            config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
            // Deeper than the default because FrameFanout holds on to the last frame.
            config.queueDepth = 5
            config.showsCursor = false
            config.pixelFormat = kCVPixelFormatType_32BGRA

            let output = WindowFrameOutput(targets: targets) { [weak self] in
                guard let feed = self else { return }
                Task { @MainActor in feed.streamStopped() }
            }
            let stream = SCStream(filter: filter, configuration: config, delegate: output)
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: output.queue)
            try await stream.startCapture()
            self.output = output
            self.stream = stream
            detail =
                window.title.flatMap { $0.isEmpty ? nil : $0 } ?? window.owningApplication?.applicationName ?? match
            state = .connected
        } catch {
            state = .disconnected
            detail = "Bildschirmaufnahme nicht erlaubt oder fehlgeschlagen"
            log.error("Window capture failed: \(error.localizedDescription)")
        }
    }

    func disconnect() {
        if let stream {
            Task { try? await stream.stopCapture() }
        }
        stream = nil
        output = nil
        state = .disconnected
        targets.clear()
    }

    private func streamStopped() {
        guard state != .disconnected else { return }
        stream = nil
        output = nil
        state = .disconnected
        detail = "Fenster geschlossen"
        targets.clear()
    }

    /// Visible windows first, then the largest one.
    private static func bestWindow(in windows: [SCWindow], matching match: String) -> SCWindow? {
        let ownBundle = Bundle.main.bundleIdentifier
        let candidates = windows.filter { window in
            guard window.windowLayer == 0, window.frame.width > 100, window.frame.height > 100,
                window.owningApplication?.bundleIdentifier != ownBundle
            else { return false }
            let title = window.title ?? ""
            let app = window.owningApplication?.applicationName ?? ""
            return title.localizedCaseInsensitiveContains(match) || app.localizedCaseInsensitiveContains(match)
        }
        return candidates.max { a, b in
            if a.isOnScreen != b.isOnScreen { return !a.isOnScreen }
            return a.frame.width * a.frame.height < b.frame.width * b.frame.height
        }
    }
}
