import Foundation
import Testing

/** Test transport isolation is itself a contract: no reply sharing and no network fallback. */
@Suite("HTTPTestSession isolation", .timeLimit(.minutes(1)))
struct HTTPTestSessionTests {
    @Test("Concurrent sessions consume only their own scripted replies")
    func sessionsConsumeOnlyTheirOwnReplies() async throws {
        let first = try HTTPTestSession(replies: [.http(Data("first".utf8), status: 200)])
        let second = try HTTPTestSession(replies: [.http(Data("second".utf8), status: 201)])
        #expect(first.baseURL.host != second.baseURL.host)
        async let firstResult = first.session.data(from: first.baseURL)
        async let secondResult = second.session.data(from: second.baseURL)
        let (firstData, firstResponse) = try await firstResult
        let (secondData, secondResponse) = try await secondResult
        #expect(firstData == Data("first".utf8))
        #expect(secondData == Data("second".utf8))
        #expect((firstResponse as? HTTPURLResponse)?.statusCode == 200)
        #expect((secondResponse as? HTTPURLResponse)?.statusCode == 201)
        #expect(first.requests.count == 1)
        #expect(second.requests.count == 1)
        #expect(first.requests.first?.url == first.baseURL)
        #expect(second.requests.first?.url == second.baseURL)
    }

    @Test("Unscripted requests fail locally instead of falling through to the network")
    func missingReplyFailsInsteadOfUsingNetwork() async throws {
        let transport = try HTTPTestSession(replies: [])
        do {
            _ = try await transport.session.data(from: transport.baseURL)
            Issue.record("Unscripted transport must fail.")
        } catch {
            #expect((error as? URLError)?.code == .resourceUnavailable)
        }
        #expect(transport.requests.count == 1)
    }
}
