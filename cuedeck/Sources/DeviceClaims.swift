import Foundation

/// Which iPhones other feeds hold, so feeds without an explicit device pick distinct, stable devices.
struct DeviceClaims {
    /// Connected to another feed right now.
    var inUse: Set<String> = []
    /// Last used by another feed, or matching another feed's explicit device id or name. A feed for "any free
    /// iPhone" leaves these alone, so a replugged phone returns to its old slot instead of swapping.
    var reserved: Set<String> = []
}
