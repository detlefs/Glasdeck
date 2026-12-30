import Foundation
import Network
import Testing
@testable import GlasdeckKit

/// HTTP server on a free port of 127.0.0.1. Mocks with URLProtocol do not go through redirects and cookies.
private final class LocalServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "LocalServer")
    private let answers: [String: (head: String, body: Data)]
    private var heads: [String] = []

    /// Heads of the requests received so far, in lower case.
    var requests: [String] { queue.sync { heads } }
    var port: UInt16 { listener.port?.rawValue ?? 0 }

    /// - Parameter answers: status line with headers, and body, by path. "PORT" stands for the port of the server.
    init(_ answers: [String: (head: String, body: Data)]) async throws {
        self.answers = answers
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return connection.cancel() }
            connection.start(queue: queue)
            receive(connection, Data())
        }
        try await withCheckedThrowingContinuation { (started: CheckedContinuation<Void, any Error>) in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready: started.resume()
                case let .failed(error): started.resume(throwing: error)
                default: return
                }
                listener.stateUpdateHandler = nil
            }
            listener.start(queue: queue)
        }
    }

    deinit { listener.cancel() }

    func url(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(port)\(path)")! }

    private func receive(_ connection: NWConnection, _ received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] data, _, isComplete, error in
            let received = received + (data ?? Data())
            guard received.suffix(4) == Data("\r\n\r\n".utf8) else {
                if isComplete || error != nil { connection.cancel() } else { receive(connection, received) }
                return
            }
            let head = String(decoding: received, as: UTF8.self)
            heads.append(head.lowercased())
            let answer = answers[head.split(separator: " ")[1].description] ?? ("404 Not Found", Data())
            let start = "HTTP/1.1 \(answer.head.replacing("PORT", with: String(port)))\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(start.utf8) + answer.body, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct WebFetcherTests {
    @Test func success() async throws {
        let server = try await LocalServer(["/ok": ("200 OK\r\nContent-Length: 4", Data("21.5".utf8))])
        #expect(try await WebFetcher().data(server.url("/ok")) == Data("21.5".utf8))
        #expect(server.requests.count == 1 && server.requests[0].contains("user-agent: glasdeck\r\n"))
    }

    @Test func errors() async throws {
        let server = try await LocalServer(["/busy": ("429 Too Many Requests", Data())])
        await #expect(throws: ConnectionError.status(404)) { try await WebFetcher().data(server.url("/missing")) }
        await #expect(throws: ConnectionError.busy) { try await WebFetcher().data(server.url("/busy")) }
    }

    @Test func followsRedirectOnTheSameHost() async throws {
        let server = try await LocalServer(["/old": ("302 Found\r\nLocation: /new", Data()), "/new": ("200 OK", Data("new".utf8))])
        #expect(try await WebFetcher().data(server.url("/old")) == Data("new".utf8))
        #expect(server.requests.count == 2)
    }

    @Test func refusesRedirectToAnotherHost() async throws {
        let server = try await LocalServer(["/away": ("302 Found\r\nLocation: http://localhost:PORT/other", Data()), "/other": ("200 OK", Data("other".utf8))])
        await #expect(throws: ConnectionError.status(302)) { try await WebFetcher().data(server.url("/away")) }
        #expect(!server.requests.contains { $0.hasPrefix("get /other") })
        // Without the rule the other host would have been reached.
        #expect(try await URLSession(configuration: .ephemeral).data(from: server.url("/away")).0 == Data("other".utf8))
    }

    @Test func refusesLargeAnswers() async throws {
        let full = Data(repeating: 65, count: WebFetcher.limit), large = full + Data([65])
        let server = try await LocalServer([
            "/full": ("200 OK", full), "/unknown": ("200 OK", large), "/known": ("200 OK\r\nContent-Length: \(large.count)", large),
        ])
        #expect(try await WebFetcher().data(server.url("/full")).count == WebFetcher.limit)
        for path in ["/unknown", "/known"] {
            await #expect(throws: ConnectionError.unexpectedAnswer) { try await WebFetcher().data(server.url(path)) }
        }
    }

    @Test func sendsNoCookies() async throws {
        let server = try await LocalServer(["/cookie": ("200 OK\r\nSet-Cookie: id=1; Path=/", Data("x".utf8))]), fetcher = WebFetcher()
        for _ in 1...2 { _ = try await fetcher.data(server.url("/cookie")) }
        #expect(server.requests.count == 2 && server.requests.allSatisfy { !$0.contains("\r\ncookie:") })
        // An ordinary session would have sent it back.
        let ordinary = URLSession(configuration: .ephemeral)
        for _ in 1...2 { _ = try await ordinary.data(from: server.url("/cookie")) }
        #expect(server.requests.last?.contains("\r\ncookie: id=1") == true)
    }

    @Test func publicNamesStayOutOfTheHomeNetwork() async throws {
        let server = try await LocalServer(["/ok": ("200 OK", Data("21.5".utf8))])
        #expect(try await WebFetcher().load(server.url("/ok"), allowsLocal: true).data == Data("21.5".utf8))
        await #expect(throws: ConnectionError.localAddress) { try await WebFetcher().load(server.url("/ok"), allowsLocal: false) }
        // Refused before anything was sent.
        #expect(server.requests.count == 1)
    }

    /// As if the name had led to a public address at the first look and to this Mac afterwards.
    @Test func theConnectedAddressCounts() async throws {
        let server = try await LocalServer(["/ok": ("200 OK", Data("21.5".utf8))])
        await #expect(throws: ConnectionError.localAddress) { try await WebFetcher().load(server.url("/ok"), allowsLocal: false) { _ in false } }
        #expect(server.requests.count == 1)
    }
}
