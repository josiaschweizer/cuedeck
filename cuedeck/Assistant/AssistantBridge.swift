import AppKit
import Supabase

/// The MCP server that Claude and ChatGPT start as `cuedeck --mcp`. It speaks MCP on stdin and stdout and passes tool
/// calls to the running app, which it opens on the first call. Listing the tools does not open the app, because AI
/// apps do that at every start.
nonisolated final class AssistantBridge: @unchecked Sendable {
    static let argument = "--mcp"

    private struct Failure: Error {
        var code: Int
        var message: String
        var data: AnyJSON?
    }

    /// Since this revision every request names its version instead of starting with "initialize".
    private static let statelessVersion = "2026-07-28"
    private static let handshakeVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private static let metaPrefix = "io.modelcontextprotocol/"

    private let tools: AnyJSON
    private let output = NSLock()
    private let calls = DispatchGroup()
    /// Only used on the reading thread.
    private var clientName = "KI"

    init() {
        // The bridge starts on the main thread, before anything else runs.
        tools = MainActor.assumeIsolated { AssistantBlocks.tools() }
    }

    func run() -> Never {
        while let line = readLine() {
            guard !line.isEmpty else { continue }
            guard let message = try? JSONDecoder().decode(AnyJSON.self, from: Data(line.utf8)).objectValue else {
                send(id: nil, .failure(Failure(code: -32700, message: "Parse error")))
                continue
            }
            handle(message)
        }
        // Calls that are still running finish and are answered.
        calls.wait()
        exit(0)
    }

    private func handle(_ message: JSONObject) {
        // Notifications have no id and get no answer.
        guard let id = message["id"], let method = message["method"]?.stringValue else { return }
        let parameters = message["params"]?.objectValue ?? [:]
        let meta = parameters["_meta"]?.objectValue ?? [:]
        let version = meta[Self.metaPrefix + "protocolVersion"]?.stringValue
        if let info = (parameters["clientInfo"] ?? meta[Self.metaPrefix + "clientInfo"])?.objectValue {
            clientName = Self.displayName(of: info["title"]?.stringValue ?? info["name"]?.stringValue)
        }
        let supported = [Self.statelessVersion] + Self.handshakeVersions
        if let version, !supported.contains(version) {
            let data: AnyJSON = ["supported": .array(supported.map(AnyJSON.string)), "requested": .string(version)]
            send(
                id: id, .failure(Failure(code: -32022, message: "Unsupported protocol version", data: data)))
            return
        }
        guard method == "tools/call" else {
            send(id: id, version: version, result(of: method, parameters))
            return
        }
        guard let tool = parameters["name"]?.stringValue else {
            send(id: id, .failure(Failure(code: -32602, message: "Missing tool name")))
            return
        }
        let request = AssistantRequest(client: clientName, tool: tool, arguments: parameters["arguments"] ?? [:])
        // In the background, because a call may wait for the user and other messages must be answered meanwhile.
        DispatchQueue.global().async(group: calls) { [self] in
            let reply = Self.call(request)
            send(id: id, version: version, .success((try? AnyJSON(encoding: reply)) ?? [:]))
        }
    }

    private func result(of method: String, _ parameters: JSONObject) -> Result<AnyJSON, Failure> {
        let capabilities: AnyJSON = ["tools": [:]]
        let server: AnyJSON = ["name": "cuedeck", "title": "Cuedeck", "version": "1"]
        let instructions = AnyJSON.string(String(decoding: AssistantResources.data("instructions.txt"), as: UTF8.self))
        switch method {
        case "initialize":
            let requested = parameters["protocolVersion"]?.stringValue ?? ""
            let version = Self.handshakeVersions.contains(requested) ? requested : Self.handshakeVersions[0]
            return .success([
                "protocolVersion": .string(version), "capabilities": capabilities, "serverInfo": server,
                "instructions": instructions,
            ])
        case "server/discover":
            return .success([
                "supportedVersions": .array(([Self.statelessVersion] + Self.handshakeVersions).map(AnyJSON.string)),
                "capabilities": capabilities, "instructions": instructions, "ttlMs": 0, "cacheScope": "private",
                "_meta": .object([Self.metaPrefix + "serverInfo": server]),
            ])
        case "tools/list": return .success(["tools": tools, "ttlMs": 0, "cacheScope": "private"])
        case "ping": return .success([:])
        default: return .failure(Failure(code: -32601, message: "Method not found: \(method)"))
        }
    }

    private func send(id: AnyJSON?, version: String? = nil, _ result: Result<AnyJSON, Failure>) {
        var message: JSONObject = ["jsonrpc": "2.0", "id": id ?? nil]
        switch result {
        case .success(let value):
            var fields = value.objectValue ?? [:]
            if version == Self.statelessVersion { fields["resultType"] = "complete" }
            message["result"] = .object(fields)
        case .failure(let failure):
            var fields: JSONObject = ["code": .integer(failure.code), "message": .string(failure.message)]
            fields["data"] = failure.data
            message["error"] = .object(fields)
        }
        guard var data = try? JSONEncoder().encode(message) else { return }
        data.append(0x0A)
        output.withLock { try? FileHandle.standardOutput.write(contentsOf: data) }
    }

    // MARK: - The running app

    private static func call(_ request: AssistantRequest) -> AssistantReply {
        guard let connection = AssistantSocket.connect() ?? openApp() else {
            return .failure("Cuedeck could not be opened. Ask the user to open the Cuedeck app and try again.")
        }
        defer { close(connection) }
        guard let message = try? JSONEncoder().encode(request),
            AssistantSocket.writeMessage(message, to: connection),
            let answer = AssistantSocket.readMessage(from: connection),
            let reply = try? JSONDecoder().decode(AssistantReply.self, from: answer)
        else {
            return .failure(
                "The connection to Cuedeck broke. The change may have been made; check with get_presentation.")
        }
        return reply
    }

    private static func openApp() -> Int32? {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        for _ in 0..<100 {
            Thread.sleep(forTimeInterval: 0.2)
            if let connection = AssistantSocket.connect() { return connection }
        }
        return nil
    }

    private static func displayName(of client: String?) -> String {
        guard let client, !client.isEmpty else { return "KI" }
        let lower = client.lowercased()
        if lower.contains("claude") { return "Claude" }
        if ["chatgpt", "codex", "openai"].contains(where: lower.contains) { return "ChatGPT" }
        return String(client.prefix(30))
    }
}

/// Texts for the AI, kept as files because they are written for it and not part of the user interface.
nonisolated enum AssistantResources {
    static func data(_ name: String) -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil), let data = try? Data(contentsOf: url)
        else {
            assertionFailure("Missing resource \(name)")
            return Data()
        }
        return data
    }
}
