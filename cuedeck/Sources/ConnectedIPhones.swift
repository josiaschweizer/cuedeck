@preconcurrency import AVFoundation
import Observation

/// iPhones plugged in right now, kept current for settings that assign a phone to a source slot.
@Observable
final class ConnectedIPhones {
    static let shared = ConnectedIPhones()

    private(set) var devices: [DeviceInfo] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        ScreenCaptureDevices.enable()
        refresh()
        let center = NotificationCenter.default
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                })
        }
    }

    func refresh() {
        devices = ScreenCaptureDevices.devices().map { DeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
    }
}
