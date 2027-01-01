import CryptoKit
import Foundation

/// Paths of pictures and videos inside a presentation: "media/<SHA-256 of the content>.<ending>". Equal files have the
/// same path, so each is stored once, and the content behind a path never changes.
nonisolated enum MediaPath {
    static let folder = "media/"

    static func path(for data: Data, ending: String) -> String {
        "\(folder)\(hash(of: data)).\(ending)"
    }

    static func hash(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// The hash in a media path, or nil for any other text.
    static func hash(in path: String) -> String? {
        guard path.hasPrefix(folder) else { return nil }
        let parts = path.dropFirst(folder.count).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].utf8.count == 64, (1...8).contains(parts[1].utf8.count),
            parts[0].utf8.allSatisfy({ isDigit($0) || (97...102).contains($0) }),
            parts[1].utf8.allSatisfy({ isDigit($0) || (97...122).contains($0) })
        else { return nil }
        return String(parts[0])
    }

    /// All media that `value` refers to, also in fields and blocks this app does not know.
    static func references(in value: JSONValue) -> Set<String> {
        var result: Set<String> = []
        value.forEachString { if hash(in: $0) != nil { result.insert($0) } }
        return result
    }

    static func references(in slide: Slide) -> Set<String> {
        (try? JSONValue(encoding: slide)).map(references) ?? []
    }

    /// By content; nil if the format is not known.
    static func mimeType(of data: Data) -> String? {
        if let format = SlideFormat(data) { return format.mimeType }
        let head = [UInt8](data.prefix(12))
        func text(_ range: Range<Int>) -> String {
            head.count >= range.upperBound ? String(decoding: head[range], as: UTF8.self) : ""
        }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if text(0..<4) == "GIF8" { return "image/gif" }
        if text(0..<4) == "RIFF", text(8..<12) == "WEBP" { return "image/webp" }
        if text(4..<8) == "ftyp" { return text(8..<12) == "qt  " ? "video/quicktime" : "video/mp4" }
        return nil
    }

    /// Formats that are compressed already. Compressing them again costs time and saves nothing.
    static func isCompressed(_ name: String) -> Bool {
        let endings = ["png", "jpg", "jpeg", "gif", "webp", "heic", "mp4", "mov", "m4v", "webm", "mp3", "m4a"]
        return endings.contains((name as NSString).pathExtension.lowercased())
    }

    private static func isDigit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }
}
