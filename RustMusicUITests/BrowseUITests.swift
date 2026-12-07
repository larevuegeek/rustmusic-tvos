import XCTest

/// Parcourt l'app en mode démo à la télécommande : l'accueil, la barre latérale, la
/// bibliothèque, un album, un artiste, les mix et la recherche, avec des captures.
final class BrowseUITests: RemoteTestCase {
    /// L'accueil : la reprise, puis les rangées en descendant ; Menu ouvre la barre latérale.
    func testHome() {
        launchDemo()
        snap("50-ecouter")
        // Le focus part de la barre latérale : → entre dans la page, sur « Reprendre »
        press(.right)
        XCTAssert(button("Reprendre").hasFocus)
        press(.down)
        snap("51-ecouter-raccourcis")
        press(.down, 2)
        snap("52-ecouter-rangees")
        press(.down, 3)
        snap("53-ecouter-bas")
        press(.menu)
        sleep(1)
        snap("54-barre-laterale")
    }

    /// Albums, puis un album ; Artistes, puis un artiste.
    func testAlbumAndArtist() {
        launchDemo()
        openTab("Albums")
        snap("60-albums")
        press(.down)
        snap("61-albums-focus")
        press(.select)
        sleep(3)
        snap("62-album")
        XCTAssert(button("Lecture").hasFocus, "À l'ouverture d'un album, le focus va sur « Lecture »")
        // Les titres sont dans la colonne de droite, après « Aléatoire »
        press(.right, 2)
        press(.down, 2)
        snap("63-album-titres")
        press(.down, 12)
        snap("64-album-bas")
        press(.menu)
        sleep(1)

        openTab("Artistes")
        snap("65-artistes")
        press(.down)
        press(.select)
        sleep(3)
        snap("66-artiste")
        press(.down, 2)
        snap("67-artiste-titres")
        press(.down, 6)
        snap("68-artiste-bas")
    }

    /// Les autres sections de la bibliothèque, un genre et une playlist.
    func testLibrarySections() {
        launchDemo()
        openTab("Morceaux")
        snap("70-morceaux")
        press(.down, 3)
        snap("71-morceaux-focus")
        openTab("Playlists")
        snap("72-playlists")
        press(.down)
        press(.select)
        sleep(3)
        snap("73-titres-aimes")
        press(.menu)
        sleep(1)
        openTab("Genres")
        snap("74-genres")
        press(.down)
        press(.select)
        sleep(3)
        snap("75-genre")
        press(.menu)
        sleep(1)
        openTab("Dossiers")
        snap("76-dossiers")
    }

    func testMixes() {
        launchDemo()
        openTab("Mix")
        snap("80-mix")
        press(.down)
        press(.select)
        sleep(3)
        snap("81-mix-page")
    }

    /// Rechercher : les recherches récentes et les genres, puis une saisie et ses résultats.
    func testSearch() {
        launchDemo()
        openTab("Rechercher")
        snap("90-recherche")
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 5))
        field.typeText("lamp")
        sleep(4)
        snap("91-recherche-resultats")
        press(.down, 2)
        snap("92-recherche-focus")
    }

    func testSettings() {
        launchDemo()
        openTab("Réglages")
        snap("95-reglages")
    }

    /// Au lancement, session ouverte : tvOS ouvre la barre latérale sur Écouter ; → entre dans la page.
    func testRelaunchStartsOnSidebar() {
        launchDemo()
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssert(button("Reprendre").waitForExistence(timeout: 30))
        sleep(3)
        snap("59-relance")
        XCTAssert(sidebarItem("Écouter").hasFocus)
        press(.right)
        XCTAssert(button("Reprendre").hasFocus)
    }
}
