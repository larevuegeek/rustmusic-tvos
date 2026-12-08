import XCTest

/// Parcourt l'accueil à la télécommande, comme un utilisateur, et en garde des captures.
final class OnboardingUITests: RemoteTestCase {

    // MARK: Parcours

    /// Démo : du premier écran jusque dans l'app, puis retour à l'accueil par la déconnexion.
    func testDemoRoundTrip() {
        launch()
        let demo = button("Essayer la démo")
        XCTAssert(demo.waitForExistence(timeout: 10))
        sleep(3)
        snap("01-serveur")
        moveFocus(to: demo)
        snap("02-serveur-focus-demo")
        remote.press(.select)

        // L'accueil de l'app, puis Réglages › Profil, et la déconnexion (confirmée)
        XCTAssert(button("Reprendre").waitForExistence(timeout: 15))
        sleep(2)
        snap("03-app-demo")
        openTab("Réglages")
        let signOut = button("Se déconnecter")
        XCTAssert(signOut.waitForExistence(timeout: 5))
        // → d'abord : descendre dans la colonne des panneaux changerait de panneau
        press(.right)
        moveFocus(to: signOut)
        remote.press(.select)
        let confirm = app.alerts.buttons["Se déconnecter"].firstMatch
        XCTAssert(confirm.waitForExistence(timeout: 5), "Pas de confirmation")
        moveFocus(to: confirm)
        remote.press(.select)
        XCTAssert(demo.waitForExistence(timeout: 10))
    }

    /// Le code d'appairage : la saisie, le clavier, et Menu qui ramène au choix du serveur.
    func testPairStep() {
        launch(["-onboardingStep", "pair"])
        let address = app.textFields["Adresse du serveur"]
        XCTAssert(address.waitForExistence(timeout: 10))
        sleep(2)
        snap("10-appairage")
        remote.press(.down)
        sleep(1)
        snap("11-appairage-focus-code")
        remote.press(.select)
        sleep(2)
        snap("12-appairage-clavier")
        remote.press(.menu)
        sleep(1)
        remote.press(.menu)
        XCTAssert(button("Essayer la démo").waitForExistence(timeout: 5))
        sleep(1)
        snap("13-retour-serveur")
    }

    func testLoginStep() {
        launch(["-onboardingStep", "login"])
        XCTAssert(app.textFields["Nom d'utilisateur ou e-mail"].waitForExistence(timeout: 10))
        sleep(2)
        snap("20-connexion")
    }

    func testTwoFactorStep() {
        launch(["-onboardingStep", "twoFactor"])
        sleep(3)
        snap("30-double-authentification")
    }

    func testProfilesStep() {
        launch(["-onboardingStep", "profiles"])
        XCTAssert(button("Camille").waitForExistence(timeout: 10))
        sleep(2)
        snap("40-profils")
        remote.press(.right)
        sleep(1)
        snap("41-profils-focus-2")
    }
}
