@preconcurrency import AVFoundation
import Foundation
import OSLog
import Observation
import SwiftUI

private let log = Logger(subsystem: "ch.josia.cuedeck", category: "DeviceOrderStore")

nonisolated struct KnownDevice: Codable, Equatable, Identifiable {
    /// `AVCaptureDevice.uniqueID`, stable for a phone across replugging.
    var id: String
    var name: String
}

/// The iPhones this Mac has seen, in the order the user chose. Position 1 is "Gerät 1", which source slot 1
/// shows. Stored app-wide in the user defaults because the phones belong to this Mac, not to one project.
@Observable
final class DeviceOrderStore {
    static let shared = DeviceOrderStore()

    private static let defaultsKey = "deviceOrder"

    private(set) var devices: [KnownDevice] = []
    private(set) var connected: Set<String> = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey) {
            do {
                devices = try JSONDecoder().decode([KnownDevice].self, from: data)
            } catch {
                log.error("Stored device order unreadable: \(error.localizedDescription)")
            }
        }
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

    /// The phone at a 1-based position, if that position is taken.
    func device(number: Int) -> KnownDevice? {
        devices.indices.contains(number - 1) ? devices[number - 1] : nil
    }

    /// Reads the plugged-in phones; unknown ones are appended, so a known phone never changes its number.
    func refresh() {
        let found = ScreenCaptureDevices.devices()
        connected = Set(found.map(\.uniqueID))
        var changed = false
        for device in found {
            if let index = devices.firstIndex(where: { $0.id == device.uniqueID }) {
                if devices[index].name != device.localizedName {
                    devices[index].name = device.localizedName
                    changed = true
                }
            } else {
                devices.append(KnownDevice(id: device.uniqueID, name: device.localizedName))
                changed = true
            }
        }
        if changed { save() }
    }

    func move(from source: IndexSet, to destination: Int) {
        devices.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func remove(_ id: String) {
        devices.removeAll { $0.id == id }
        save()
    }

    private func save() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(devices), forKey: Self.defaultsKey)
        } catch {
            log.error("Saving device order failed: \(error.localizedDescription)")
        }
    }
}
