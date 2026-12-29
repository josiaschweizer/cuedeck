import Foundation

/// A message for the AI, in English like all texts it gets.
nonisolated struct AssistantError: LocalizedError {
    var errorDescription: String?

    init(_ message: String) { errorDescription = message }
}
