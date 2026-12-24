import Foundation
import Testing

/** Scripted transport replies. A pending reply stays suspended until URLSession cancellation, without sleeps. */
enum HTTPStubReply {
    case http(Data, status: Int)
    case nonHTTP(Data)
    case failure(URLError.Code)
    case pending

    static func json(_ object: [String: Any], status: Int = 200) throws -> Self {
        .http(try JSONSerialization.data(withJSONObject: object), status: status)
    }
}

/** Owns an ephemeral session and a host-scoped script. Every request is intercepted, including unexpected requests. */
final class HTTPTestSession {
    let baseURL: URL
    let session: URLSession
    private let script: HTTPRequestScript
    private let host: String

    init(replies: [HTTPStubReply]) throws {
        let host = "test-\(UUID().uuidString.lowercased()).invalid"
        self.host = host
        baseURL = try #require(URL(string: "https://\(host)/service"))
        let script = HTTPRequestScript(replies: replies)
        self.script = script
        ScriptedURLProtocol.register(script, host: host)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedURLProtocol.self]
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    var requests: [URLRequest] { script.requests }

    func nextRequest() async throws -> URLRequest {
        var iterator = script.events.makeAsyncIterator()
        let request = await iterator.next()
        return try #require(request)
    }

    static func body(of request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    deinit {
        session.invalidateAndCancel()
        ScriptedURLProtocol.unregister(host: host)
        script.finish()
    }
}

/** Mutable script state is protected by its lock; event continuations are safe to yield from URLProtocol callbacks. */
private final class HTTPRequestScript: @unchecked Sendable {
    let events: AsyncStream<URLRequest>
    private let continuation: AsyncStream<URLRequest>.Continuation
    private let lock = NSLock()
    private var replies: [HTTPStubReply]
    private var recorded: [URLRequest] = []

    init(replies: [HTTPStubReply]) {
        self.replies = replies
        let stream = AsyncStream<URLRequest>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    var requests: [URLRequest] { lock.withLock { recorded } }

    func accept(_ request: URLRequest) -> HTTPStubReply? {
        let reply: HTTPStubReply? = lock.withLock {
            recorded.append(request)
            return replies.isEmpty ? nil : replies.removeFirst()
        }
        continuation.yield(request)
        return reply
    }

    func finish() { continuation.finish() }
}

/** The registry is lock-protected and keyed by each session's unique host, not a shared mutable response handler. */
private final class ScriptedURLProtocol: URLProtocol, @unchecked Sendable {
    private static let registryLock = NSLock()
    private static var scripts: [String: HTTPRequestScript] = [:]

    static func register(_ script: HTTPRequestScript, host: String) {
        registryLock.withLock { scripts[host] = script }
    }

    static func unregister(host: String) {
        _ = registryLock.withLock { scripts.removeValue(forKey: host) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
            let host = url.host,
            let script = Self.registryLock.withLock({ Self.scripts[host] })
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        do {
            let recorded = try Self.recordable(request)
            guard let reply = script.accept(recorded) else {
                client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
                return
            }
            switch reply {
            case .http(let data, let status):
                guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil) else {
                    client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                    return
                }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            case .nonHTTP(let data):
                let response = URLResponse(url: url, mimeType: "application/json", expectedContentLength: data.count, textEncodingName: "utf-8")
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            case .failure(let code):
                client?.urlProtocol(self, didFailWithError: URLError(code))
            case .pending:
                break
            }
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func recordable(_ request: URLRequest) throws -> URLRequest {
        guard request.httpBody == nil, let stream = request.httpBodyStream else {
            return request
        }
        stream.open()
        defer { stream.close() }
        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else {
                throw stream.streamError ?? URLError(.cannotDecodeContentData)
            }
            if count == 0 { break }
            body.append(contentsOf: buffer.prefix(count))
        }
        var recorded = request
        recorded.httpBody = body
        return recorded
    }
}
