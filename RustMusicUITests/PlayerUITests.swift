import XCTest

/// Le lecteur plein écran, en mode démo, à la télécommande : ouvert par une écoute, la barre de
/// progression, les panneaux (paroles, file, fiche), la minuterie, la sortie audio, puis Menu
/// qui le referme, et l'onglet « En lecture ».
final class PlayerUITests: RemoteTestCase {
    /// « Reprendre » de l'accueil relance la dernière écoute et ouvre le lecteur.
    func testResumeOpensPlayer() {
        launchDemo()
        press(.right)
        XCTAssert(button("Reprendre").hasFocus)
        press(.select)
        XCTAssert(button("Paroles").waitForExistence(timeout: 10), "« Reprendre » n'a pas ouvert le lecteur")
        sleep(2)
        XCTAssert(button("Pause").exists, "« Reprendre » n'a pas relancé la lecture")
        snap("96-reprise")
        press(.menu)
        sleep(2)
        XCTAssert(button("Reprendre").hasFocus, "Menu ramène à l'accueil, sur « Reprendre »")
    }

    /// Lance l'album du haut de la grille des albums : le lecteur s'ouvre.
    private func playFirstAlbum(_ extra: [String] = []) {
        launchDemo(extra)
        openTab("Albums")
        press(.down)
        press(.select)
        sleep(3)
        XCTAssert(button("Lecture").hasFocus, "À l'ouverture d'un album, le focus va sur « Lecture »")
        press(.select)
        XCTAssert(button("Paroles").waitForExistence(timeout: 10), "Le lecteur ne s'est pas ouvert")
        sleep(3)
    }

    func testPlayerOpensOnPlayAndClosesWithMenu() {
        playFirstAlbum()
        snap("80-lecteur")
        XCTAssert(button("Pause").hasFocus, "À l'ouverture du lecteur, le focus va sur la lecture")

        // Lecture/pause de la télécommande : une seule bascule par appui
        press(.playPause)
        sleep(1)
        XCTAssertFalse(button("Pause").exists, "Lecture/pause n'a pas mis en pause")
        press(.playPause)
        sleep(1)
        XCTAssert(button("Pause").exists, "Lecture/pause n'a pas relancé la lecture")

        // La barre de progression : ↑, puis → avance de 10 s
        press(.up)
        snap("81-lecteur-progression")
        press(.right, 3)
        snap("82-lecteur-avance")
        press(.down)

        // Menu referme le lecteur : retour à l'album, focus sur « Lecture »
        press(.menu)
        sleep(2)
        XCTAssertFalse(button("Paroles").exists, "Menu n'a pas refermé le lecteur")
        XCTAssert(button("Lecture").hasFocus, "Retour à l'album, sur « Lecture »")
        snap("83-retour-album")

        // Lecture/pause marche aussi hors du lecteur : en pause depuis l'album
        press(.playPause)
        sleep(1)

        // L'onglet « En lecture » rouvre le lecteur dans la barre latérale (en pause)
        openTab("En lecture")
        snap("84-onglet-en-lecture")
        XCTAssertFalse(button("Pause").exists, "Lecture/pause n'a pas mis en pause depuis l'album")
        press(.right)
        sleep(1)
        snap("85-onglet-en-lecture-focus")
        // Dans l'onglet, une seule bascule par appui
        press(.playPause)
        sleep(1)
        XCTAssert(button("Pause").exists, "Lecture/pause n'a pas relancé la lecture dans l'onglet")
    }

    func testPanels() {
        playFirstAlbum(["-demoLyrics"])

        moveFocus(to: button("Paroles"))
        press(.select)
        sleep(3)
        snap("86-paroles")
        // ↑ : la barre de progression, puis les paroles
        press(.up, 2)
        snap("87-paroles-focus")
        press(.up, 2)
        snap("87b-paroles-parcours")
        // Menu referme le panneau, pas le lecteur
        press(.menu)
        sleep(1)
        XCTAssert(button("Paroles").exists, "Menu a refermé le lecteur au lieu du panneau")
        snap("88-panneau-referme")

        // ← → sur la barre de progression déplacent la lecture : on redescend d'abord
        press(.down, 2)
        moveFocus(to: button("À suivre"))
        press(.select)
        sleep(2)
        snap("89-file")
        press(.up, 2)
        snap("90-file-focus")
        press(.down)
        snap("90b-file-suivant")
        press(.menu)
        sleep(1)

        press(.down, 2)
        moveFocus(to: button("Infos"))
        press(.select)
        sleep(2)
        snap("91-infos")
        press(.up, 2)
        snap("92-infos-focus")
        press(.down, 3)
        snap("92b-infos-bas")
        press(.menu)
        sleep(1)
    }

    func testSheets() {
        playFirstAlbum()

        moveFocus(to: button("Minuterie"))
        press(.select)
        sleep(2)
        snap("93-minuterie")
        press(.menu)
        sleep(1)

        moveFocus(to: button("Écouter sur"))
        press(.select)
        sleep(3)
        snap("94-sortie")
        press(.menu)
        sleep(1)

        moveFocus(to: button("Plus d'actions"))
        press(.select)
        sleep(1)
        snap("95-menu-morceau")
        press(.menu)
        sleep(1)
    }
}

