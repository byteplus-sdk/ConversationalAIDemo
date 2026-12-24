import Foundation
import Testing
@testable import ConversationalAIDemo

/** Call errors expose the supplied user-facing message without losing context. */
@Suite("CallError contracts")
struct CallErrorTests {
    @Suite("Description")
    struct DescriptionTests {
        @Test("Localized description preserves the message", arguments: ["", "Test failure.", "First line\nSecond line"])
        func localizedDescriptionReturnsSuppliedMessage(message: String) {
            let error = CallError(message: message)
            #expect(error.message == message)
            #expect(error.errorDescription == message)
            #expect(error.localizedDescription == message)
        }
    }
}
