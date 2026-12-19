@preconcurrency import AVFoundation
import CoreMediaIO
import Observation

enum ScreenCaptureDevices {
    /// Without this, connected iPhones do not show up as `AVCaptureDevice`.
    static func enable() {
        var prop = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var allow: UInt32 = 1
        CMIOObjectSetPropertyData(
            CMIOObjectID(kCMIOObjectSystemObject), &prop, 0, nil,
            UInt32(MemoryLayout<UInt32>.size), &allow)
    }

    /// iPhones register as external "muxed" devices (video and audio).
    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.external], mediaType: .muxed,
            position: .unspecified
        ).devices
    }
}

struct DeviceInfo: Identifiable, Hashable {
    let id: String
    let name: String
}

/// iPhone screen over USB, like QuickTime: CoreMediaIO exposes iOS devices as capture devices and
/// AVFoundation delivers the picture. Used by the prototype lab; screen blocks use `USBFeed`.
@Observable
final class USBDeviceSource: VideoSource {
    var displayName = "iPhone per USB"
    var state: SourceState = .disconnected
    var message = ""
    var devices: [DeviceInfo] = []
    /// nil means the first iPhone found.
    var preferredDeviceID: String?
    private(set) var currentDeviceID: String?

    let session = AVCaptureSession()
    let previewLayer: AVCaptureVideoPreviewLayer
    var layer: CALayer { previewLayer }

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var isStarting = false
    private let sessionQueue = DispatchQueue(label: "ch.josia.cuedeck.usb")

    init(preferredDeviceID: String? = nil) {
        self.preferredDeviceID = preferredDeviceID
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.backgroundColor = CGColor(gray: 0, alpha: 1)
        ScreenCaptureDevices.enable()

        // Plugging in and out needs no interaction.
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: AVCaptureDevice.wasConnectedNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.deviceListChanged(autoConnect: true) }
            })
        observers.append(
            center.addObserver(
                forName: AVCaptureDevice.wasDisconnectedNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.deviceListChanged(autoConnect: false) }
            })
    }

    func setFill(_ fill: Bool) {
        previewLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }

    func start() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        guard await AVCaptureDevice.requestAccess(for: .video) else {
            message = "Kamerazugriff verweigert. Systemeinstellungen > Datenschutz & Sicherheit > Kamera."
            state = .disconnected
            return
        }

        ScreenCaptureDevices.enable()
        let found = ScreenCaptureDevices.devices()
        devices = found.map { DeviceInfo(id: $0.uniqueID, name: $0.localizedName) }

        guard let device = found.first(where: { preferredDeviceID == nil || $0.uniqueID == preferredDeviceID }) else {
            state = .disconnected
            message =
                "Kein iPhone gefunden. Kabel einstecken, iPhone entsperren und «Vertrauen» bestätigen. Das Gerät erscheint oft erst nach ein paar Sekunden."
            return
        }
        if device.uniqueID == currentDeviceID, session.isRunning {
            state = .connected
            return
        }

        state = .connecting
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) { session.addInput(input) }
        } catch {
            session.commitConfiguration()
            state = .disconnected
            message = "Gerät lässt sich nicht öffnen: \(error.localizedDescription)"
            return
        }
        session.commitConfiguration()

        currentDeviceID = device.uniqueID
        displayName = device.localizedName
        let session = self.session
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async {
                if !session.isRunning { session.startRunning() }
                continuation.resume()
            }
        }
        state = .connected
        message = ""
    }

    func stop() {
        let session = self.session
        sessionQueue.async { session.stopRunning() }
        currentDeviceID = nil
        state = .disconnected
    }

    private func deviceListChanged(autoConnect: Bool) {
        let found = ScreenCaptureDevices.devices()
        devices = found.map { DeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
        if let current = currentDeviceID, !found.contains(where: { $0.uniqueID == current }) {
            stop()
            message = "iPhone ausgesteckt."
        }
        if autoConnect, state == .disconnected {
            Task { await start() }
        }
    }
}
