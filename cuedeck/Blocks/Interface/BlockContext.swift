import Foundation

/// What blocks need to render live content. In the editor there are no timers or sources, so blocks show
/// static placeholders and results come straight from the document.
struct BlockContext {
    var timers: TimerStore?
    var sources: SourceHub?
    var results: [String: Double?] = [:]
    /// Files of the presentation by path, for image blocks.
    var media: [String: Data] = [:]
    var slotLabels: [String: String] = [:]

    func result(_ timer: String) -> Double? {
        if let timers { return timers.result(timer) }
        return results[timer] ?? nil
    }
}
