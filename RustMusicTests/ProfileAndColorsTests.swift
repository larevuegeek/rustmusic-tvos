import SwiftUI
import Testing
@testable import RustMusic

@MainActor
struct ProfileAndColorsTests {
    // MARK: Couleurs

    /// Les dix couleurs de la 0.5 : leur rendu est validé, il ne doit pas bouger.
    @Test(arguments: ["#22C55E", "#14B8A6", "#06B6D4", "#3B82F6", "#6366F1", "#A855F7", "#EC4899", "#EF4444", "#F97316", "#F59E0B"])
    func `les couleurs de la 0_5 ne changent pas`(hex: String) throws {
        let color = try #require(Color(hexString: hex))
        #expect(Palette.dark(accent: color).accent.hexString == hex)
        #expect(Palette.dark(accent: color).accentText.hexString == color.lerp(.white, 0.3).hexString)
        #expect(Palette.light(accent: color).accent.hexString == color.lerp(.black, 0.12).hexString)
        #expect(Palette.light(accent: color).accentText.hexString == color.lerp(.black, 0.45).hexString)
        #expect(Palette.light(accent: color).brand.hexString == hex)
    }

    @Test(arguments: ["#000000", "#FFFFFF", "#000080", "#FFFF66", "#0B0D0C"])
    func `une couleur libre reste visible, jusqu'au noir et au blanc`(hex: String) throws {
        let color = try #require(Color(hexString: hex))
        for p in [Palette.dark(accent: color), .light(accent: color)] {
            #expect(p.accent.contrast(with: p.background) >= (p.isDark ? 2.6 : 1.5))
            #expect(p.accentText.contrast(with: p.background) >= (p.isDark ? 4.5 : 4))
            #expect(p.brand.contrast(with: .black) >= 2.6)
            #expect(color.faceInk.contrast(with: color) >= 2)
        }
    }

    @Test func `quinze couleurs différentes, toutes nommées`() {
        #expect(accentPresets.count == 15)
        #expect(Set(accentPresets.map(\.0)).count == 15)
        #expect(Set(accentPresets.map(\.1.hexString)).count == 15)
    }

    @Test func `une couleur hors du sRGB garde un code valable`() {
        let hex = Color(.displayP3, red: 1, green: 0, blue: 0).hexString
        #expect(hex == "#FF0000")
    }

    // MARK: Profil

    @Test func `la photo passe devant l'icône, l'avatar du bureau aussi`() {
        let photo = Profil(id: 3, name: "Zoé", avatar: "3 a.jpg", icon: "lune")
        #expect(profilePhotoURL(photo, server: "http://s:1")?.absoluteString == "http://s:1/api/account/profils/3/avatar?v=3%20a.jpg")
        #expect(profilePhotoURL(Profil(id: 3, name: "Zoé", icon: "lune"), server: "http://s:1") == nil)
        let desktop = Profil(id: 3, name: "Zoé", avatar: "preset:headphones", icon: "lune")
        #expect(profilePhotoURL(desktop, server: "http://s:1") == nil)
        #expect(profileSymbol(desktop) == "headphones")
        #expect(profileSymbol(Profil(id: 3, name: "Zoé", icon: "lune")) == "moon.fill")
        #expect(profileSymbol(Profil(id: 3, name: "Zoé", icon: "inconnue")) == nil)
    }

    @Test func `chaque icône existe sur l'appareil`() {
        for icon in profileIcons { #expect(UIImage(systemName: icon.symbol) != nil, "\(icon.symbol)") }
    }

    @Test func `choisir une icône retire la photo, y revenir la garde`() {
        var draft = ProfileDraft(Profil(id: 3, name: "Zoé", avatar: "3.jpg", icon: "lune"))
        #expect(draft.face == .avatar && !draft.removesAvatar)
        draft.face = .icon("radio")
        #expect(draft.removesAvatar && draft.preview.avatar == nil && draft.preview.icon == "radio")
        draft.face = .avatar
        #expect(!draft.removesAvatar && draft.preview.avatar == "3.jpg" && draft.preview.icon == "lune")
        draft.face = .letter
        #expect(draft.preview.icon == nil)
    }

    @Test func `un nom de deux à soixante-quatre lettres, sans compter les espaces autour`() {
        var draft = ProfileDraft(Profil(id: 3, name: "Zoé"))
        #expect(draft.isValid)
        draft.name = "  Z  "
        #expect(!draft.isValid)
        draft.name = String(repeating: "a", count: 65)
        #expect(!draft.isValid)
    }

    @Test func `le profil modifié revient du serveur`() async throws {
        let suite = "rm-profil-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: SessionStore.installedKey)
        let store = SessionStore(defaults: defaults)
        store.update { $0.serverUrl = DemoServer.url; $0.profilId = DemoServer.profilId }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repository = Repository(client: ApiClient(store: store, reach: Reachability(), cacheDir: dir), store: store, offlineDir: dir)

        let before = try #require(try await repository.me().profils.first)
        var draft = ProfileDraft(before)
        draft.name = " Zoé "
        draft.color = "#3B82F6"
        draft.face = .icon("vinyle")
        try await draft.save(repository)
        #expect(repository.profilVersion == 1)
        let after = try #require(try await repository.me().profils.first)
        #expect(after.name == "Zoé" && after.color == "#3B82F6" && after.icon == "vinyle")

        // La démo est partagée par les tests : elle retrouve son profil
        try await repository.updateProfil(before.id, name: before.name, color: before.color, icon: before.icon)
        #expect(try await repository.me().profils.first?.icon == nil)
    }
}
