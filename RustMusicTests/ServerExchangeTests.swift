import Foundation
import Testing
@testable import RustMusic

/// Les échanges qui changent quelque chose sur le serveur, avec un vrai aller-retour HTTP : ce qui
/// part, dans quel ordre, et ce que l'app en garde.
@MainActor
struct ServerExchangeTests {
    private func makeRepository(_ server: CsrfServer) throws -> Repository {
        let suite = "rm-exchange-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: SessionStore.installedKey)
        let store = SessionStore(defaults: defaults)
        store.update { $0.serverUrl = server.url; $0.profilId = 3 }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        return Repository(client: ApiClient(store: store, reach: Reachability(), cacheDir: dir), store: store, offlineDir: dir)
    }

    private nonisolated static let done = #"{"valid":true,"data":null}"#

    // MARK: Profil

    @Test func `modifier un profil envoie nom, couleur et icône, puis retire la photo`() async throws {
        let server = try await CsrfServer.start { _ in (200, Self.done) }
        defer { server.stop() }
        let repository = try makeRepository(server)
        var draft = ProfileDraft(Profil(id: 3, name: "Zoé", avatar: "3.jpg"))
        draft.name = " Zoé B "
        draft.color = "#3B82F6"
        draft.face = .icon("lune")
        try await draft.save(repository)

        #expect(server.requests.map(\.line) == ["PUT /api/account/profils/3", "DELETE /api/account/profils/3/avatar"])
        let body = try JSONDecoder().decode(ProfilRequest.self, from: Data(try #require(server.requests.first).body.utf8))
        #expect(body == ProfilRequest(name: "Zoé B", color: "#3B82F6", icon: "lune"))
        #expect(repository.profilVersion == 1)
    }

    @Test func `garder la photo ne la retire pas du serveur`() async throws {
        let server = try await CsrfServer.start { _ in (200, Self.done) }
        defer { server.stop() }
        let repository = try makeRepository(server)
        var draft = ProfileDraft(Profil(id: 3, name: "Zoé", avatar: "3.jpg"))
        draft.name = "Zoé B"
        try await draft.save(repository)
        #expect(server.requests.map(\.line) == ["PUT /api/account/profils/3"])
    }

    @Test func `une photo que le serveur refuse de retirer laisse voir le reste changé`() async throws {
        let server = try await CsrfServer.start { $0.method == "DELETE" ? (500, "") : (200, Self.done) }
        defer { server.stop() }
        let repository = try makeRepository(server)
        await #expect(throws: (any Error).self) {
            try await repository.updateProfil(3, name: "Zoé", color: "#3B82F6", icon: nil, removePhoto: true)
        }
        #expect(repository.profilVersion == 1)
    }

    @Test func `un profil refusé ne change rien`() async throws {
        let server = try await CsrfServer.start { _ in (200, #"{"valid":false,"message":"Nom déjà pris"}"#) }
        defer { server.stop() }
        let repository = try makeRepository(server)
        await #expect(throws: (any Error).self) {
            try await repository.updateProfil(3, name: "Zoé", color: "#3B82F6", icon: nil, removePhoto: true)
        }
        #expect(server.requests.count == 1)
        #expect(repository.profilVersion == 0)
    }
}
