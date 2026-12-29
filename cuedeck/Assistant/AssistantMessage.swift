import Foundation
import Supabase

/// One tool call from the bridge process to the running app.
nonisolated struct AssistantRequest: Codable {
    /// Shown to the user, e.g. "Claude".
    var client: String
    var tool: String
    var arguments: AnyJSON
}

/// The result as MCP defines it.
nonisolated struct AssistantReply: Codable {
    var content: [Content] = []
    var isError = false

    struct Content: Codable {
        var type: String
        var text: String?
        /// Base64.
        var data: String?
        var mimeType: String?

        static func text(_ text: String) -> Content { Content(type: "text", text: text) }

        static func jpeg(_ data: Data) -> Content {
            Content(type: "image", data: data.base64EncodedString(), mimeType: "image/jpeg")
        }
    }

    static func text(_ text: String) -> AssistantReply { AssistantReply(content: [.text(text)]) }

    static func failure(_ message: String) -> AssistantReply {
        AssistantReply(content: [.text(message)], isError: true)
    }
}

nonisolated extension AnyJSON {
    init<Value: Encodable>(encoding value: Value) throws {
        self = try JSONDecoder().decode(AnyJSON.self, from: JSONEncoder().encode(value))
    }

    func decoded<Value: Decodable>(as type: Value.Type) throws -> Value {
        try JSONDecoder().decode(type, from: JSONEncoder().encode(self))
    }
}
