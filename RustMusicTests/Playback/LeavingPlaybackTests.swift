import Foundation
import Testing
@testable import RustMusic

/// Ce qui se passe quand on quitte une écoute : changement de profil, retour d'un appareil du réseau.
@MainActor
struct LeavingPlaybackTests {
    private typealias F = PlaybackFixtures

    /// Un lecteur complet, préférences et fichiers à part ; `server` : son adresse, s'il en faut un.
    private func makePlayer(server: String? = nil) throws -> (player: Player, client: ApiClient, repository: Repository, store: SessionStore) {
        let suite = "rm-leaving-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: SessionStore.installedKey)
        let store = SessionStore(defaults: defaults)
        store.update { $0.serverUrl = server; $0.profilId = 1 }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        let client = ApiClient(store: store, reach: Reachability(), cacheDir: dir)
        let repository = Repository(client: client, store: store, offlineDir: dir)
        return (Player(repository: repository, client: client, store: store), client, repository, store)
    }

    @Test func `changer de profil garde la position quittee et ne la donne pas a l'autre`() async throws {
        let (player, _, repository, store) = try makePlayer()
        player.restore(F.tracks(3), startIndex: 1, startPosition: 42)
        while player.current == nil { await Task.yield() }

        // Tout de suite, avant l'écriture différée
        player.stop()
        store.update { $0.profilId = 2 }
        #expect(repository.localResume() == nil)
        try await Task.sleep(for: .milliseconds(800))
        #expect(repository.localResume() == nil)

        store.update { $0.profilId = 1 }
        let kept = try #require(repository.localResume())
        #expect(kept.tracks.map(\.id) == ["t0", "t1", "t2"])
        #expect(kept.index == 1)
        #expect(kept.positionMs == 42_000)
    }

    @Test func `une reponse tardive d'un appareil du reseau rendu ne change rien`() throws {
        let (player, client, repository, _) = try makePlayer()
        let remote = RemoteOutput(client: client, repository: repository, feed: player)
        var left = 0
        remote.onLeft = { left += 1 }
        let json = #"{"device":{"id":"d","name":"Salon"},"queue":[],"index":0,"playing":true,"position":12,"volume":30}"#
        remote.apply(try AppJSON.decode(NetworkPlayerStatus.self, from: Data(json.utf8)))
        remote.apply(NetworkPlayerStatus())
        #expect(!player.isPlaying)
        #expect(player.clock.position == 0)
        #expect(remote.volume == nil)
        #expect(left == 0)
    }

    @Test func `le volume en attente ne part pas vers un appareil rendu`() async throws {
        let server = try await CsrfServer.start()
        defer { server.stop() }
        let (player, client, repository, _) = try makePlayer(server: server.url)
        let remote = RemoteOutput(client: client, repository: repository, feed: player)
        remote.setVolume(80)
        remote.leave()
        try await Task.sleep(for: .milliseconds(500))
        #expect(server.requests.isEmpty)
        #expect(remote.volume == nil)
    }

    @Test func `le bouton propose « Pause » dès le chargement`() throws {
        let (player, _, _, _) = try makePlayer()
        func state(playing: Bool, buffering: Bool) -> FeedState {
            FeedState(current: F.track("a"), isPlaying: playing, isBuffering: buffering, duration: 10, queue: [F.track("a")], queueVersion: Versions.next(),
                      index: 0, shuffle: false, repeatMode: .off, hasNext: false, upNext: [], played: [], orderVersion: Versions.next())
        }
        player.publish(state(playing: false, buffering: true))
        #expect(player.isStarted)
        player.publish(state(playing: true, buffering: false))
        #expect(player.isStarted)
        player.publish(state(playing: false, buffering: false))
        #expect(!player.isStarted)
    }
}
