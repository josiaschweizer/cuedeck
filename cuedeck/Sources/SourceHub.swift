import AVFoundation
import Foundation
import Observation

/// Source slots of a running presentation. Each slot lists sources (main, fallbacks) with one active;
/// each source has exactly one feed no matter how many slots, blocks and views show it. Feeds reconnect on
/// their own, at once on plug-in and otherwise through a watchdog. Nothing here may halt the presentation:
/// failures only end up as "not connected".
@Observable
final class SourceHub {
    let slots: [String: SourceSlot]
    /// Index of the active source per slot; 0 is the main source.
    private(set) var activeIndex: [String: Int] = [:]
    /// Keyed by `feedKey(for:)`.
    private(set) var feeds: [String: any LiveFeed] = [:]

    @ObservationIgnored private var fanouts: [String: FrameFanout] = [:]
    @ObservationIgnored private var lastAttempt: [String: Date] = [:]
    @ObservationIgnored private var watchdog: Timer?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var running = false

    init(slots: [String: SourceSlot]) {
        self.slots = slots
        for id in slots.keys { fanouts[id] = FrameFanout() }
    }

    func fanout(for slot: String) -> FrameFanout? { fanouts[slot] }

    func activeRef(for slot: String) -> SourceRef? {
        guard let refs = slots[slot]?.sources, !refs.isEmpty else { return nil }
        return refs[min(activeIndex[slot] ?? 0, refs.count - 1)]
    }

    func feed(for slot: String) -> (any LiveFeed)? {
        feedKey(for: slot).flatMap { feeds[$0] }
    }

    func state(of slot: String) -> SourceState {
        feed(for: slot)?.state ?? .disconnected
    }

    func usesFallback(_ slot: String) -> Bool { (activeIndex[slot] ?? 0) > 0 }

    func start() {
        guard !running else { return }
        running = true
        // Enable early: iPhones often appear only a few seconds after this.
        ScreenCaptureDevices.enable()
        let needsCamera = slots.values.contains { $0.sources.contains { $0.type != "window" } }
        if needsCamera, AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            Task {
                _ = await AVCaptureDevice.requestAccess(for: .video)
                self.tick(force: true)
            }
        }

        let center = NotificationCenter.default
        observers.append(
            center.addObserver(forName: AVCaptureDevice.wasConnectedNotification, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.tick(force: true) }
            })
        observers.append(
            center.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main) {
                [weak self] note in
                let id = (note.object as? AVCaptureDevice)?.uniqueID
                MainActor.assumeIsolated {
                    guard let self, let id else { return }
                    for case let feed as USBFeed in self.feeds.values { feed.deviceRemoved(id) }
                }
            })
        watchdog = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        rebuild()
    }

    func stop() {
        running = false
        watchdog?.invalidate()
        watchdog = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        for feed in feeds.values { feed.disconnect() }
        feeds = [:]
    }

    func switchSource(_ slot: String) {
        guard let count = slots[slot]?.sources.count, count > 1 else { return }
        activeIndex[slot] = ((activeIndex[slot] ?? 0) + 1) % count
        fanouts[slot]?.clear()
        rebuild()
    }

    private func claims(except feed: any LiveFeed) -> DeviceClaims {
        let others = feeds.values.filter { $0 !== feed }.compactMap { $0 as? USBFeed }
        guard !others.isEmpty else { return DeviceClaims() }
        let devices = ScreenCaptureDevices.devices()
        var claims = DeviceClaims()
        claims.inUse = Set(others.compactMap(\.claimedDeviceID))
        claims.reserved = Set(others.compactMap(\.lastDeviceID))
        for device in devices where others.contains(where: { $0.reserves(device) }) {
            claims.reserved.insert(device.uniqueID)
        }
        // A phone assigned to any slot, even as an inactive fallback, never goes to a slot set to "any iPhone".
        for ref in slots.values.flatMap(\.sources) {
            if let id = ref.deviceId, !id.isEmpty { claims.reserved.insert(id) }
        }
        return claims
    }

    private func deviceNumber(ofSlot slot: String) -> Int? {
        slots.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.firstIndex(of: slot).map { $0 + 1 }
    }

    /// Equal sources share a feed. A USB source without device id or name means "any free iPhone", so two
    /// slots like that must get separate feeds; otherwise both would show the same phone.
    private func feedKey(for slot: String) -> String? {
        guard let ref = activeRef(for: slot) else { return nil }
        let isAnyIPhone = ref.type != "window" && (ref.deviceId ?? "").isEmpty && (ref.match ?? "").isEmpty
        return isAnyIPhone ? "\(ref.key)|\(slot)" : ref.key
    }

    /// Creates feeds for the active sources, drops unused ones and wires each feed to its slots.
    private func rebuild() {
        guard running else { return }
        var wanted: [String: (ref: SourceRef, slot: String)] = [:]
        for slot in slots.keys {
            if let ref = activeRef(for: slot), let key = feedKey(for: slot) { wanted[key] = (ref, slot) }
        }
        for (key, feed) in feeds where wanted[key] == nil {
            feed.disconnect()
            feeds[key] = nil
        }
        for (key, entry) in wanted where feeds[key] == nil {
            let ref = entry.ref
            if ref.type == "window" {
                feeds[key] = WindowFeed(ref: ref)
            } else {
                let isNumbered = (ref.deviceId ?? "").isEmpty && (ref.match ?? "").isEmpty
                feeds[key] = USBFeed(ref: ref, deviceNumber: isNumbered ? deviceNumber(ofSlot: entry.slot) : nil)
            }
        }
        for (key, feed) in feeds {
            let targets = slots.keys.sorted()
                .filter { feedKey(for: $0) == key }
                .compactMap { fanouts[$0] }
            feed.targets.set(targets)
        }
        tick(force: true)
    }

    /// Retries disconnected feeds. USB discovery is cheap; window lookups at most every 4 s.
    /// Feeds with an explicit device go first so "any free iPhone" feeds cannot take their phone; the rest
    /// follow slot order, so the first plugged-in phone lands in the first slot.
    private func tick(force: Bool = false) {
        guard running else { return }
        let now = Date()
        let ordered = feeds.sorted { a, b in
            let aExplicit = (a.value as? USBFeed)?.hasExplicitDevice ?? false
            let bExplicit = (b.value as? USBFeed)?.hasExplicitDevice ?? false
            return aExplicit != bExplicit ? aExplicit : a.key < b.key
        }
        for (key, feed) in ordered where feed.state == .disconnected {
            let interval: TimeInterval = feed is WindowFeed ? 4 : 0
            if !force, let last = lastAttempt[key], now.timeIntervalSince(last) < interval { continue }
            lastAttempt[key] = now
            Task {
                // Computed when the task runs, after earlier feeds of this tick have claimed their device.
                await feed.connect(avoiding: self.claims(except: feed))
            }
        }
    }
}
