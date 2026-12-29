import Compression
import Foundation

/// Minimal ZIP reader and writer without third-party code.
/// Writes Deflate (or Stored when Deflate does not help), reads Stored and Deflate.
nonisolated enum ZipArchive {
    enum ZipError: Error, LocalizedError {
        case corrupt(String)
        case unsupported(String)

        var errorDescription: String? {
            switch self {
            case .corrupt(let reason): "Projektdatei ist beschädigt: \(reason)"
            case .unsupported(let reason): "Projektdatei nicht unterstützt: \(reason)"
            }
        }
    }

    // MARK: - Writing

    static func write(_ entries: [String: Data]) throws -> Data {
        var out = Data()
        var central = Data()
        var count: UInt16 = 0

        for (name, raw) in entries.sorted(by: { $0.key < $1.key }) {
            let crc = CRC32.checksum(raw)
            var method: UInt16 = 8
            // PNG is compressed already; trying again would only slow down saving.
            var payload = name.hasSuffix(".png") ? raw : deflate(raw) ?? raw
            if payload.count >= raw.count {
                payload = raw
                method = 0
            }
            let nameData = Data(name.utf8)
            let offset = UInt32(out.count)

            // Local file header
            out.append(le32: 0x0403_4b50)
            out.append(le16: 20)  // version needed
            out.append(le16: 0x0800)  // flags: UTF-8 names
            out.append(le16: method)
            out.append(le16: 0)  // time
            out.append(le16: 0x0021)  // date 1980-01-01
            out.append(le32: crc)
            out.append(le32: UInt32(payload.count))
            out.append(le32: UInt32(raw.count))
            out.append(le16: UInt16(nameData.count))
            out.append(le16: 0)  // extra
            out.append(nameData)
            out.append(payload)

            // Central directory header
            central.append(le32: 0x0201_4b50)
            central.append(le16: 0x031E)  // made by: Unix, 3.0
            central.append(le16: 20)
            central.append(le16: 0x0800)
            central.append(le16: method)
            central.append(le16: 0)
            central.append(le16: 0x0021)
            central.append(le32: crc)
            central.append(le32: UInt32(payload.count))
            central.append(le32: UInt32(raw.count))
            central.append(le16: UInt16(nameData.count))
            central.append(le16: 0)  // extra
            central.append(le16: 0)  // comment
            central.append(le16: 0)  // disk
            central.append(le16: 0)  // internal attrs
            central.append(le32: UInt32(0o100644) << 16)  // external attrs: rw-r--r--
            central.append(le32: offset)
            central.append(nameData)
            count += 1
        }

        let centralOffset = UInt32(out.count)
        out.append(central)
        // End of central directory
        out.append(le32: 0x0605_4b50)
        out.append(le16: 0)
        out.append(le16: 0)
        out.append(le16: count)
        out.append(le16: count)
        out.append(le32: UInt32(central.count))
        out.append(le32: centralOffset)
        out.append(le16: 0)
        return out
    }

    // MARK: - Reading

    static func read(_ data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { throw ZipError.corrupt("zu kurz") }

        // Find the end of central directory record; the archive comment is at most 64 KiB.
        var eocd = -1
        var i = bytes.count - 22
        let lowest = max(0, bytes.count - 22 - 65_535)
        while i >= lowest {
            if u32(bytes, i) == 0x0605_4b50 {
                eocd = i
                break
            }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.corrupt("Verzeichnis fehlt") }

        let total = Int(u16(bytes, eocd + 10))
        var cursor = Int(u32(bytes, eocd + 16))
        var result: [String: Data] = [:]

        for _ in 0..<total {
            guard cursor + 46 <= bytes.count, u32(bytes, cursor) == 0x0201_4b50 else {
                throw ZipError.corrupt("Eintrag")
            }
            let flags = u16(bytes, cursor + 8)
            let method = u16(bytes, cursor + 10)
            let compSize = Int(u32(bytes, cursor + 20))
            let size = Int(u32(bytes, cursor + 24))
            let nameLen = Int(u16(bytes, cursor + 28))
            let extraLen = Int(u16(bytes, cursor + 30))
            let commentLen = Int(u16(bytes, cursor + 32))
            let localOffset = Int(u32(bytes, cursor + 42))
            guard cursor + 46 + nameLen <= bytes.count else { throw ZipError.corrupt("Name") }
            let name = String(decoding: bytes[(cursor + 46)..<(cursor + 46 + nameLen)], as: UTF8.self)
            cursor += 46 + nameLen + extraLen + commentLen

            if name.hasSuffix("/") || name.hasPrefix("__MACOSX/") { continue }
            if flags & 0x1 != 0 { throw ZipError.unsupported("verschlüsselt") }

            guard localOffset + 30 <= bytes.count, u32(bytes, localOffset) == 0x0403_4b50 else {
                throw ZipError.corrupt("Dateikopf")
            }
            let start = localOffset + 30 + Int(u16(bytes, localOffset + 26)) + Int(u16(bytes, localOffset + 28))
            guard start + compSize <= bytes.count else { throw ZipError.corrupt("Daten") }
            let payload = Array(bytes[start..<(start + compSize)])

            switch method {
            case 0: result[name] = Data(payload)
            case 8: result[name] = try inflate(payload, size: size)
            default: throw ZipError.unsupported("Methode \(method)")
            }
        }
        return result
    }

    // MARK: - Helpers

    private static func u16(_ bytes: [UInt8], _ i: Int) -> UInt16 {
        UInt16(bytes[i]) | UInt16(bytes[i + 1]) << 8
    }

    private static func u32(_ bytes: [UInt8], _ i: Int) -> UInt32 {
        UInt32(bytes[i]) | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2]) << 16 | UInt32(bytes[i + 3]) << 24
    }

    /// Raw Deflate: Apple's COMPRESSION_ZLIB is Deflate without the zlib header, which is what ZIP needs.
    private static func deflate(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        let capacity = data.count + 1024
        var dst = [UInt8](repeating: 0, count: capacity)
        let n = data.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
            compression_encode_buffer(
                &dst, capacity,
                src.bindMemory(to: UInt8.self).baseAddress!, data.count,
                nil, COMPRESSION_ZLIB)
        }
        return n > 0 ? Data(dst[0..<n]) : nil
    }

    private static func inflate(_ src: [UInt8], size: Int) throws -> Data {
        if size == 0 { return Data() }
        guard !src.isEmpty else { throw ZipError.corrupt("leer") }
        var dst = [UInt8](repeating: 0, count: size)
        let n = src.withUnsafeBufferPointer { s in
            compression_decode_buffer(&dst, size, s.baseAddress!, src.count, nil, COMPRESSION_ZLIB)
        }
        guard n == size else { throw ZipError.corrupt("Entpacken") }
        return Data(dst)
    }
}

nonisolated enum CRC32 {
    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB8_8320 ^ (c >> 1)) : (c >> 1) }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) in
            for byte in buf {
                crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

nonisolated extension Data {
    mutating func append(le16 v: UInt16) {
        append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8)])
    }

    mutating func append(le32 v: UInt32) {
        append(contentsOf: [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)])
    }
}
