import XCTest

/// Les réglages à la télécommande : chaque rubrique en descendant la colonne de gauche, puis
/// quelques choix dans la rubrique (qualité, couleur d'accent), avec des captures.
final class SettingsUITests: RemoteTestCase {
    /// Descendre la colonne ouvre chaque rubrique à droite.
    func testPanes() {
        launchDemo()
        openTab("Réglages")
        // Le focus arrive dans la colonne des rubriques, sur la première (le profil)
        XCTAssert(focused.label.contains("Invité"), "Le focus part du profil, pas de \(focused.label)")
        snap("80-reglages-profil")
        let panes = ["81-apparence", "82-qualite", "83-volume", "84-stockage", "85-suivi", "86-bibliotheque", "87-securite", "88-serveur", "89-a-propos"]
        for name in panes {
            press(.down)
            sleep(1)
            snap(name)
        }
        XCTAssert(element("POLITIQUE DE CONFIDENTIALITÉ").exists, "La dernière rubrique montre la politique de confidentialité")
    }

    /// Choisir une qualité la coche ; revenir à gauche retrouve la rubrique ouverte.
    func testQualityChoice() {
        launchDemo()
        openTab("Réglages")
        press(.down, 2)
        XCTAssert(element("Qualité d'écoute").exists)
        // → arrive sur le choix le plus proche de la rubrique : « Haute qualité »
        press(.right)
        XCTAssert(button("Haute qualité").hasFocus, "Focus sur \(focused.label)")
        press(.select)
        sleep(1)
        snap("90-qualite-choisie")
        XCTAssert(button("Haute qualité").isSelected, "Le choix est coché")
        // Retour à gauche : sur « Qualité d'écoute », pas sur la ligne la plus proche
        press(.left)
        XCTAssert(focused.label.contains("Qualité d'écoute"), "Le focus revient sur la rubrique ouverte, pas sur \(focused.label)")
        // Remettre la qualité d'origine
        press(.right)
        moveFocus(to: button("Sans perte"))
        press(.select)
    }

    /// Une autre couleur d'accent repeint l'app tout de suite.
    func testAccent() {
        launchDemo()
        openTab("Réglages")
        press(.down)
        press(.right)
        press(.right, 3)
        press(.select)
        sleep(1)
        snap("91-accent")
        // Retour au vert
        press(.left, 3)
        press(.select)
    }

    /// La couleur libre se choisit dans la planche des nuances, puis reste cochée.
    func testFreeColor() {
        launchDemo()
        openTab("Réglages")
        press(.down)
        press(.right)
        let free = app.buttons["couleur-libre"]
        moveFocus(to: free)
        press(.select)
        sleep(1)
        snap("96-planche-couleurs")
        press(.down, 4)
        press(.right, 2)
        press(.select)
        sleep(1)
        snap("97-couleur-libre")
        XCTAssert(free.isSelected, "La couleur libre est cochée")
        // Retour au vert
        moveFocus(to: button("Vert"))
        press(.select)
    }

    /// Une icône et une couleur choisies pour le profil se voient dès l'enregistrement.
    func testEditProfile() {
        launchDemo()
        openTab("Réglages")
        press(.right)
        moveFocus(to: app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Modifier le profil'")).firstMatch)
        press(.select)
        sleep(1)
        snap("98-modifier-profil")
        moveFocus(to: button("Icône 2"))
        press(.select)
        moveFocus(to: button("Framboise"))
        press(.select)
        snap("99-profil-choisi")
        moveFocus(to: button("Enregistrer"))
        press(.select)
        sleep(2)
        snap("99b-profil-modifie")
        XCTAssertFalse(button("Enregistrer").exists, "La fiche se ferme une fois le profil enregistré")
    }

    /// Épingler un artiste l'ajoute aux raccourcis de l'accueil ; l'appui long sur le raccourci
    /// l'en retire.
    func testPinArtist() {
        launchDemo()
        openTab("Artistes")
        press(.down)
        press(.select)
        sleep(3)
        let pin = button("Épingler à l'accueil")
        XCTAssert(pin.waitForExistence(timeout: 5), "Pas de bouton pour épingler l'artiste")
        moveFocus(to: pin)
        press(.select)
        sleep(2)
        snap("92-artiste-epingle")
        XCTAssert(button("Retirer de l'accueil").exists, "Le bouton dit maintenant « Retirer de l'accueil »")

        // Retour à la liste, puis à l'accueil : le raccourci suit les titres aimés
        press(.menu)
        sleep(1)
        openTab("Écouter")
        press(.right)
        press(.down)
        press(.right)
        snap("93-accueil-raccourci-epingle")
        // Maintenir le bouton central : le menu du raccourci
        remote.press(.select, forDuration: 1.5)
        sleep(1)
        snap("94-menu-raccourci")
        // Les entrées d'un menu ne sont pas des boutons ; la première a déjà le focus
        XCTAssert(element("Retirer de l'accueil").waitForExistence(timeout: 3), "Le menu propose de retirer le raccourci")
        XCTAssert(element("Masquer").exists, "Le menu propose de masquer le raccourci")
        press(.select)
        sleep(2)
        snap("95-accueil-raccourci-retire")
        XCTAssertFalse(element("Clara Vent").exists, "Le raccourci a quitté l'accueil")
    }
}
