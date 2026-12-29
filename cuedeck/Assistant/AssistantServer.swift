import Foundation
import OSLog

nonisolated private let log = Logger(subsystem: "ch.josia.cuedeck", category: "AssistantServer")

/// Receives tool calls of AI apps in the running app. Each connection carries one call.
nonisolated enum AssistantServer {
    static func start() {
        guard let listener = AssistantSocket.listen() else {
            log.error("Listening failed: \(String(cString: strerror(errno)))")
            return
        }
        Thread.detachNewThread {
            while true {
                guard let connection = AssistantSocket.accept(on: listener) else {
                    // For example out of file descriptors; without a pause this would spin.
                    Thread.sleep(forTimeInterval: 0.1)
                    continue
                }
                DispatchQueue.global().async { answer(connection) }
            }
        }
    }

    private static func answer(_ connection: Int32) {
        guard let message = AssistantSocket.readMessage(from: connection),
            let request = try? JSONDecoder().decode(AssistantRequest.self, from: message)
        else {
            close(connection)
            return
        }
        Task {
            let reply = await AssistantTools.run(request)
            DispatchQueue.global().async {
                if let data = try? JSONEncoder().encode(reply) {
                    _ = AssistantSocket.writeMessage(data, to: connection)
                }
                close(connection)
            }
        }
    }
}
