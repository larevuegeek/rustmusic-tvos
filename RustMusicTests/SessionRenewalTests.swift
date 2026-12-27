import Foundation
import Network
import os
import Testing
@testable import RustMusic

/// Le renouvellement de session face à la protection CSRF du serveur : un cookie gardé par l'app
/// le faisait refuser (403), et la première lecture déconnectait.
@MainActor
struct SessionRenewalTests {
    @Test func `la première lecture après la connexion garde la session`() async throws {
        // Le trousseau est celui de l'app : on le rend comme on l'a trouvé
        let key = "session.tokens"
        let kept = Keychain.read(key)
        defer { if let kept { Keychain.write(key, kept) } else { Keychain.delete(key) } }

        let server = try await CsrfServer.start()
        defer { server.stop() }
        let suite = "rm-csrf-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: SessionStore.installedKey)
        let store = SessionStore(defaults: defaults)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let client = ApiClient(store: store, reach: Reachability(), cacheDir: dir)

        // Choix du serveur, puis sonde de joignabilité : c'est là que le cookie arrivait
        let (url, _) = try await client.probe(server.url)
        store.update { $0.serverUrl = url; $0.accessToken = "a0"; $0.refreshToken = "r0" }
        #expect(await client.ping())

        // Le chargeur audio demande un jeton frais avant le premier morceau
        await client.freshToken()

        #expect(store.current.isSignedIn)
        #expect(store.current.accessToken == "a1")
        #expect(store.current.refreshToken == "r1")
        #expect(server.requests.map(\.path) == ["/api/server", "/api/server", "/api/auth/refresh"])
        #expect(server.requests.allSatisfy { $0.cookie == nil })
        #expect(server.requests.allSatisfy { $0.isApp })
    }

    /// Le serveur invalide l'ancien jeton dès le renouvellement : une app arrêtée juste après doit
    /// retrouver le nouveau. Sans `await` : le fil principal n'a pas encore repris la main.
    @Test func `des jetons renouvelés survivent à un arrêt immédiat`() throws {
        let key = "session.tokens"
        let kept = Keychain.read(key)
        defer { if let kept { Keychain.write(key, kept) } else { Keychain.delete(key) } }
        let suite = "rm-tokens-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: SessionStore.installedKey)

        let store = SessionStore(defaults: defaults)
        store.update { $0.accessToken = "a0"; $0.refreshToken = "r0" }
        store.updateFromAnyThread { $0.accessToken = "a1"; $0.refreshToken = "r1" }

        let relaunched = SessionStore(defaults: defaults)
        #expect(relaunched.current.accessToken == "a1")
        #expect(relaunched.current.refreshToken == "r1")
    }
}

/// Un petit serveur HTTP local qui applique les règles de RustMusic Server : cookie `csrf_token`
/// posé sur un GET, puis exigé en en-tête sur un POST sans `Authorization: Bearer`.
nonisolated final class CsrfServer: Sendable {
    struct Request: Sendable {
        var method: String
        var path: String
        var headers: [String: String]
        var body = ""
        var line: String { "\(method) \(path)" }
        var cookie: String? { headers["cookie"] }
        var isApp: Bool { headers["x-rustmusic-client"] == "mobile" }
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "rustmusic.tests.csrf-server")
    /// Les réponses propres à un test (code HTTP, corps) ; nil : celle du serveur par défaut.
    private let reply: @Sendable (Request) -> (status: Int, body: String)?
    private let received = OSAllocatedUnfairLock<[Request]>(initialState: [])

    var url: String { "http://127.0.0.1:\(listener.port?.rawValue ?? 0)" }
    var requests: [Request] { received.withLock { $0 } }

    private init(_ reply: @escaping @Sendable (Request) -> (status: Int, body: String)?) throws {
        self.reply = reply
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    static func start(_ reply: @escaping @Sendable (Request) -> (status: Int, body: String)? = { _ in nil }) async throws -> CsrfServer {
        let server = try CsrfServer(reply)
        server.listener.newConnectionHandler = { [weak server] connection in
            guard let server else { return connection.cancel() }
            connection.start(queue: server.queue)
            server.read(connection, Data())
        }
        let states = AsyncStream<NWListener.State> { continuation in
            server.listener.stateUpdateHandler = { continuation.yield($0) }
        }
        server.listener.start(queue: server.queue)
        for await state in states {
            if case .ready = state { break }
            if case .failed(let error) = state { throw error }
        }
        return server
    }

    func stop() { listener.cancel() }

    private func read(_ connection: NWConnection, _ soFar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [self] data, _, ended, error in
            let bytes = soFar + (data ?? Data())
            if let request = Self.parse(bytes) {
                received.withLock { $0.append(request) }
                connection.send(content: reply(request).map { Self.response($0.status, $0.body) } ?? Self.respond(to: request), completion: .contentProcessed { _ in connection.cancel() })
            } else if ended || error != nil {
                connection.cancel()
            } else {
                read(connection, bytes)
            }
        }
    }

    /// La requête, une fois son corps arrivé en entier.
    private static func parse(_ bytes: Data) -> Request? {
        guard let end = bytes.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        var lines = String(decoding: bytes[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let body = bytes[end.upperBound...]
        guard body.count >= Int(headers["content-length"] ?? "0") ?? 0 else { return nil }
        return Request(method: String(first[0]), path: String(first[1]), headers: headers, body: String(decoding: body, as: UTF8.self))
    }

    private static func respond(to request: Request) -> Data {
        let hasCookie = request.cookie?.contains("csrf_token=") == true
        if request.method == "GET" {
            // Une application voit son cookie effacé ; tout autre client en reçoit un
            let cookie = request.isApp ? "csrf_token=; Path=/; SameSite=Strict; Max-Age=0"
                : hasCookie ? nil : "csrf_token=jeton; Path=/; SameSite=Strict; Max-Age=86400"
            return response(200, #"{"valid":true,"data":{"product":"rustmusic-server","name":"Test","installed":true}}"#, cookie: cookie)
        }
        let bearer = request.headers["authorization"]?.lowercased().hasPrefix("bearer ") == true
        if hasCookie, !bearer, request.headers["x-csrf-token"] == nil { return response(403, "CSRF token mismatch") }
        return response(200, #"{"valid":true,"data":{"session_id":"s1","access_token":"a1","refresh_token":"r1"}}"#)
    }

    private static func response(_ status: Int, _ body: String, cookie: String? = nil) -> Data {
        var head = "HTTP/1.1 \(status) \(status == 200 ? "OK" : "Forbidden")\r\nContent-Type: application/json\r\n"
        head += "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n"
        if let cookie { head += "Set-Cookie: \(cookie)\r\n" }
        return Data((head + "\r\n" + body).utf8)
    }
}
