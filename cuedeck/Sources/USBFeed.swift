@preconcurrency import AVFoundation
import OSLog
import Observation

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "USBFeed")

/// iPhone screen over USB, delivered as frames so several displays can share one capture session.
@Observable
final class USBFeed: LiveFeed {
    let ref: SourceRef
    private(set) var state: SourceState = .disconnected
    private(set) var detail = ""
    @ObservationIgnored let targets = FeedTargets()
    @ObservationIgnored private(set) var claimedDeviceID: String?
    /// Kept after a disconnect so the same phone comes back to this slot when replugged.
    @ObservationIgnored private(set) var lastDeviceID: String?

    @ObservationIgnored private let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCaptureVideoDataOutput()
    @ObservationIgnored private let sink: CaptureSink
    @ObservationIgnored private var connecting = false
    @ObservationIgnored private var errorObserver: NSObjectProtocol?
    private let sessionQueue = DispatchQueue(label: "ch.josia.cuedeck.usb-feed")

    /// Position in the device manager this feed shows; nil for sources that name a device themselves.
    let deviceNumber: Int?

    init(ref: SourceRef, deviceNumber: Int? = nil) {
        self.ref = ref
        self.deviceNumber = deviceNumber
        sink = CaptureSink(targets: targets)
        output.alwaysDiscardsLateVideoFrames = true
        // YUV avoids a color conversion; the display layer renders it directly.
        let yuv = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        if output.availableVideoPixelFormatTypes.contains(yuv) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: yuv]
        }
        output.setSampleBufferDelegate(sink, queue: sink.queue)
        if session.canAddOutput(output) { session.addOutput(output) }

        errorObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.disconnect()
                self?.detail = "Verbindung unterbrochen"
            }
        }
    }

    func connect(avoiding claims: DeviceClaims) async {
        guard state == .disconnected, !connecting else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            detail = "Kamerazugriff fehlt (Systemeinstellungen > Datenschutz > Kamera)"
            return
        }
        ScreenCaptureDevices.enable()
        let devices = ScreenCaptureDevices.devices()
        guard let device = pick(from: devices, avoiding: claims) else {
            detail =
                devices.isEmpty
                ? "kein iPhone eingesteckt" : "passendes iPhone nicht gefunden"
            return
        }

        connecting = true
        defer { connecting = false }
        state = .connecting
        claimedDeviceID = device.uniqueID
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { throw CocoaError(.featureUnsupported) }
            session.addInput(input)
        } catch {
            session.commitConfiguration()
            claimedDeviceID = nil
            state = .disconnected
            detail = "Gerät lässt sich nicht öffnen"
            log.error("Opening \(device.localizedName) failed: \(error.localizedDescription)")
            return
        }
        session.commitConfiguration()

        let session = self.session
        let running = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            sessionQueue.async {
                if !session.isRunning { session.startRunning() }
                cont.resume(returning: session.isRunning)
            }
        }
        // Unplugged or disconnected while starting.
        guard claimedDeviceID == device.uniqueID else { return }
        guard running else {
            claimedDeviceID = nil
            state = .disconnected
            detail = "Aufnahme startet nicht"
            return
        }
        lastDeviceID = device.uniqueID
        detail = device.localizedName
        state = .connected
        log.info("Connected to \(device.localizedName)")
    }

    func disconnect() {
        let session = self.session
        sessionQueue.async {
            session.stopRunning()
            session.beginConfiguration()
            for input in session.inputs { session.removeInput(input) }
            session.commitConfiguration()
        }
        claimedDeviceID = nil
        state = .disconnected
        targets.clear()
    }

    func deviceRemoved(_ id: String) {
        guard id == claimedDeviceID else { return }
        disconnect()
        detail = "ausgesteckt"
    }

    var hasExplicitDevice: Bool { explicitDeviceID != nil || explicitMatch != nil }

    /// Whether this feed asks for exactly this device by id or name.
    func reserves(_ device: AVCaptureDevice) -> Bool {
        if let id = explicitDeviceID { return device.uniqueID == id }
        if let match = explicitMatch { return device.localizedName.localizedCaseInsensitiveContains(match) }
        return false
    }

    // "…" is the placeholder used in the requirements' example file.
    private var explicitDeviceID: String? {
        ref.deviceId.flatMap { $0.isEmpty || $0 == "…" ? nil : $0 }
    }

    private var explicitMatch: String? {
        ref.match.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Exact device id or name match first, then the phone at this feed's device number.
    private func pick(from devices: [AVCaptureDevice], avoiding claims: DeviceClaims) -> AVCaptureDevice? {
        if explicitDeviceID != nil || explicitMatch != nil {
            return devices.first { reserves($0) && !claims.inUse.contains($0.uniqueID) }
        }
        if let deviceNumber {
            // Strict: "Gerät 2" shows only that phone, so replugging never swaps the frames.
            guard let wanted = DeviceOrderStore.shared.device(number: deviceNumber) else { return nil }
            return devices.first { $0.uniqueID == wanted.id && !claims.inUse.contains($0.uniqueID) }
        }
        let free = devices.filter { !claims.inUse.contains($0.uniqueID) && !claims.reserved.contains($0.uniqueID) }
        return free.first { $0.uniqueID == lastDeviceID } ?? free.first
    }
}
