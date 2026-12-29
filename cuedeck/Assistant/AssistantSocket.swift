import Foundation

/// Unix socket between the bridge process and the running app. It lies in the app's sandbox container, so unlike a
/// network port it is out of reach for web pages and other computers.
nonisolated enum AssistantSocket {
    static var path: String { URL.temporaryDirectory.appending(path: "assistant.sock").path }

    /// A listening socket, or nil if that is not possible. The app started last takes over the path.
    static func listen() -> Int32? {
        unlink(path)
        return open { Darwin.bind($0, $1, $2) == 0 && Darwin.listen($0, 8) == 0 && chmod(path, 0o600) == 0 }
    }

    static func connect() -> Int32? {
        open { Darwin.connect($0, $1, $2) == 0 }
    }

    /// Only processes of the same user may connect.
    static func accept(on listener: Int32) -> Int32? {
        let descriptor = Darwin.accept(listener, nil, nil)
        guard descriptor >= 0 else { return nil }
        var user: uid_t = 0
        var group: gid_t = 0
        guard getpeereid(descriptor, &user, &group) == 0, user == getuid() else {
            close(descriptor)
            return nil
        }
        ignoreBrokenPipe(descriptor)
        return descriptor
    }

    /// nil if the connection broke.
    static func readMessage(from descriptor: Int32) -> Data? {
        guard let header = read(headerSize, from: descriptor) else { return nil }
        let size = header.reduce(0) { $0 << 8 | Int($1) }
        guard size <= maximumSize else { return nil }
        return read(size, from: descriptor)
    }

    /// The size goes first. Ending the message by closing one direction is not reliable: the end gets lost if it is
    /// sent before the other side has accepted the connection.
    static func writeMessage(_ message: Data, to descriptor: Int32) -> Bool {
        let size = UInt32(clamping: message.count)
        let packet = withUnsafeBytes(of: size.bigEndian) { Data($0) } + message
        return packet.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let count = write(descriptor, bytes.baseAddress?.advanced(by: offset), bytes.count - offset)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                offset += count
            }
            return true
        }
    }

    private static let headerSize = MemoryLayout<UInt32>.size
    private static let maximumSize = 64 * 1024 * 1024

    private static func read(_ size: Int, from descriptor: Int32) -> Data? {
        var data = Data(capacity: size)
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while data.count < size {
            let count = Darwin.read(descriptor, &buffer, min(buffer.count, size - data.count))
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return nil }
            data.append(contentsOf: buffer[0..<count])
        }
        return data
    }

    private static func open(_ start: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Bool) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { target in
            bytes.withUnsafeBytes { target.copyMemory(from: $0) }
        }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        ignoreBrokenPipe(descriptor)
        let isStarted = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                start(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard isStarted else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    /// Without this, writing to a client that has gone ends the whole app.
    private static func ignoreBrokenPipe(_ descriptor: Int32) {
        var isOn: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &isOn, socklen_t(MemoryLayout<Int32>.size))
    }
}
