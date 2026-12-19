import AppKit
import Observation

/// Captures the next key press for "Taste drücken". Only one recording runs at a time across all windows; the
/// press is swallowed so it does not also trigger the control that has focus (Space, Return, Esc).
@Observable
final class KeyRecorder {
    static let shared = KeyRecorder()

    private(set) var activeID: UUID?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var onKey: ((String) -> Void)?

    private init() {}

    func start(id: UUID, onKey: @escaping (String) -> Void) {
        stop()
        activeID = id
        self.onKey = onKey
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let name = PresentationKey.name(for: event) else { return event }
            let handler = self.onKey
            self.stop()
            handler?(name)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        onKey = nil
        activeID = nil
    }
}
