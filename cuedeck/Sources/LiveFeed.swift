import Foundation

/// A live picture source for screen blocks. Unlike `VideoSource` (used by the lab) a feed has no preview layer
/// of its own; it hands frames to `FeedTargets`, so one capture session serves any number of displays.
protocol LiveFeed: AnyObject {
    var ref: SourceRef { get }
    var state: SourceState { get }
    /// Shown in the presenter view, e.g. the device name or why it is not connected.
    var detail: String { get }
    var targets: FeedTargets { get }
    /// Lets two USB slots without a device id pick different iPhones.
    var claimedDeviceID: String? { get }
    /// Fails silently: the state stays disconnected and `SourceHub` retries later.
    func connect(avoiding claims: DeviceClaims) async
    func disconnect()
}
