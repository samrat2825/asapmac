import Foundation
import FoundationModels

/// Apple's on-device model: macOS 26 and later, with Apple Intelligence on. Elsewhere the chat is not offered.
/// Only macOS 26 API here, so the release builds with that SDK too.
enum Assistant {
    static var available: Bool {
        if #available(macOS 26, *), case .available = SystemLanguageModel.default.availability { true } else { false }
    }

    /// One conversation, which remembers its earlier turns. Each element of a stream is the whole reply so far.
    static func conversation() -> (String) -> AsyncThrowingStream<String, Error> {
        guard #available(macOS 26, *), available else {
            return { _ in AsyncThrowingStream { $0.finish(throwing: Failure(errorDescription: "This needs macOS 26 or later with Apple Intelligence turned on.")) } }
        }
        // Without the second sentence it says it has set timers that nobody set.
        let fresh = { LanguageModelSession(instructions: "Answer briefly and plainly. You cannot do anything on this Mac, such as set timers or open apps, so never say that you have.") }
        var session = fresh()
        return { question in
            AsyncThrowingStream { reply in
                let task = Task { @MainActor in
                    do {
                        for try await part in session.streamResponse(to: question) { reply.yield(part.content) }
                        reply.finish()
                    } catch {
                        // The window is small. The error's type differs between macOS 26 and 27; its name says which it is.
                        let name = String(describing: error)
                        if name.contains("exceededContextWindowSize") || name.contains("contextSizeExceeded") {
                            session = fresh()
                            reply.finish(throwing: Failure(errorDescription: "This chat got too long, so I've forgotten it. Ask again."))
                        } else {
                            reply.finish(throwing: error)
                        }
                    }
                }
                reply.onTermination = { _ in task.cancel() }
            }
        }
    }

    struct Failure: LocalizedError { var errorDescription: String? }
}
