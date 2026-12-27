import XCTest

/// Les captures de la fiche App Store (Apple TV, 3840 × 2160), en mode démo, dans une langue.
///
/// Ne tourne que si `STORE_LANG` est donné (fr, en, es, de, it ou ru), sinon le test est sauté :
///
///     TEST_RUNNER_STORE_LANG=en TEST_RUNNER_SCREENSHOT_DIR=<dossier> xcodebuild … \
///       -only-testing:RustMusicUITests/AppStoreScreenshots test
///
/// Les captures s'appellent `store-<langue>-01-ecouter.png`… (voir AppStore/README.md).
final class AppStoreScreenshots: RemoteTestCase {
    /// Les libellés dont le parcours a besoin, par langue (catalogue Localizable.xcstrings).
    private static let labels: [String: [String: String]] = [
        "fr": ["listen": "Écouter", "mixes": "Mix", "albums": "Albums", "search": "Rechercher", "settings": "Réglages", "lyrics": "Paroles"],
        "en": ["listen": "Listen", "mixes": "Mixes", "albums": "Albums", "search": "Search", "settings": "Settings", "lyrics": "Lyrics"],
        "es": ["listen": "Escuchar", "mixes": "Mixes", "albums": "Álbumes", "search": "Buscar", "settings": "Ajustes", "lyrics": "Letras"],
        "de": ["listen": "Anhören", "mixes": "Mixe", "albums": "Alben", "search": "Suchen", "settings": "Einstellungen", "lyrics": "Songtext"],
        "it": ["listen": "Ascolta", "mixes": "Mix", "albums": "Album", "search": "Cerca", "settings": "Impostazioni", "lyrics": "Testo"],
        "ru": ["listen": "Слушать", "mixes": "Миксы", "albums": "Альбомы", "search": "Поиск", "settings": "Настройки", "lyrics": "Текст"],
    ]
    private static let locales = ["fr": "fr_FR", "en": "en_US", "es": "es_ES", "de": "de_DE", "it": "it_IT", "ru": "ru_RU"]

    private var lang = "fr"
    private func label(_ key: String) -> String { Self.labels[lang]![key]! }

    private func shot(_ number: Int, _ name: String) {
        snap(String(format: "store-%@-%02d-%@", lang, number, name))
    }

    func testStoreScreenshots() throws {
        guard let lang = ProcessInfo.processInfo.environment["STORE_LANG"], Self.labels[lang] != nil else {
            throw XCTSkip("STORE_LANG absent : captures de la fiche non demandées")
        }
        self.lang = lang
        launch(["-demo", "-demoLyrics", "-AppleLanguages", "(\(lang))", "-AppleLocale", Self.locales[lang]!])
        XCTAssert(sidebarItem(label("listen")).waitForExistence(timeout: 45), "Accueil de la démo jamais affiché")
        sleep(4)

        // 1. L'accueil, le focus sur la reprise
        press(.right)
        sleep(2)
        shot(1, "ecouter")

        // 2. Les mix, le focus sur le premier
        openTab(label("mixes"))
        press(.down)
        sleep(3)
        shot(2, "mix")

        // 3. Les albums, puis 4. un album
        openTab(label("albums"))
        press(.down)
        sleep(2)
        shot(3, "albums")
        press(.select)
        sleep(4)
        shot(4, "album")

        // 5. Le lecteur (« Lecture » a le focus à l'ouverture de l'album), puis 6. les paroles
        press(.select)
        sleep(5)
        shot(5, "lecteur")
        moveFocus(to: button(label("lyrics")))
        press(.select)
        sleep(4)
        shot(6, "paroles")
        press(.menu)
        sleep(1)
        press(.menu)
        sleep(2)

        // 7. La recherche
        openTab(label("search"))
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 5))
        field.typeText("lamp")
        sleep(4)
        // Sous le clavier (une ou deux rangées selon la langue) : les filtres, puis le bouton
        // d'écoute du meilleur résultat (le bandeau est une section de focus sur toute sa
        // largeur, ↓ y entre depuis n'importe quel filtre). En français, « Écouter » est aussi
        // une entrée de la barre latérale, d'où le `minX`.
        let onListen = { self.focused.label.contains(self.label("listen")) && self.focused.frame.minX > 200 }
        var downs = 0
        while !onListen() && downs < 4 {
            press(.down)
            sleep(1)
            downs += 1
        }
        XCTAssert(onListen(), "Focus pas sur le bouton d'écoute (focus sur \(focused.label))")
        sleep(1)
        shot(7, "recherche")

        // 8. Les réglages, panneau Apparence
        openTab(label("settings"))
        press(.down)
        sleep(2)
        shot(8, "reglages")
    }
}
