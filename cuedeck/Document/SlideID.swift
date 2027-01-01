import Foundation

/// Slide ids are file names (`slides/<id>.json`), so they may only contain letters, digits, "-" and "_".
nonisolated enum SlideID {
    private static let maxLength = 64

    static func isSafe(_ id: String) -> Bool {
        (1...maxLength).contains(id.utf8.count) && id.utf8.allSatisfy(isAllowed)
    }

    /// Replaces unsafe and repeated ids. The same ids always give the same result, so an old file opened twice has the
    /// same slides. File systems may ignore case, so "A" and "a" count as repeated. Same rules as `safeSlideIDs` in the
    /// web version.
    static func safe(_ ids: [String]) -> [String] {
        // Ids that are fine keep their name, even if an unsafe one before them would become the same.
        var used = Set(ids.filter(isSafe).map { $0.lowercased() })
        var seen: Set<String> = []
        return ids.map { id in
            if isSafe(id), seen.insert(id.lowercased()).inserted { return id }
            let text = String(decoding: id.unicodeScalars.prefix(maxLength - 8).map(replacement), as: UTF8.self)
            let base = text.isEmpty ? "slide" : text
            var candidate = base
            var suffix = 2
            while !used.insert(candidate.lowercased()).inserted {
                candidate = "\(base)-\(suffix)"
                suffix += 1
            }
            return candidate
        }
    }

    private static func replacement(_ scalar: Unicode.Scalar) -> UInt8 {
        guard let byte = UInt8(exactly: scalar.value), isAllowed(byte) else { return UInt8(ascii: "-") }
        return byte
    }

    private static func isAllowed(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "-"), UInt8(ascii: "_"):
            true
        default: false
        }
    }
}
