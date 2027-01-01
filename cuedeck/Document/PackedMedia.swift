import Foundation
import Synchronization

/// Media of one presentation as they lie in its .cuedeck file, so saving copies them instead of compressing them again.
/// Safe because the content behind a media path never changes; other files are not kept.
nonisolated final class PackedMedia: Sendable {
    private let entries = Mutex<[String: ZipArchive.Packed]>([:])

    subscript(path: String) -> ZipArchive.Packed? {
        get { entries.withLock { $0[path] } }
        set {
            guard MediaPath.hash(in: path) != nil else { return }
            entries.withLock { $0[path] = newValue }
        }
    }
}
