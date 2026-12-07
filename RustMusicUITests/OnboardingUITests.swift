import XCTest

/// Parcourt l'accueil à la télécommande, comme un utilisateur, et en garde des captures.
///
/// Les captures sont jointes au résultat du test, et écrites dans le dossier `SCREENSHOT_DIR`
/// s'il est donné (`TEST_RUNNER_SCREENSHOT_DIR=… xcodebuild test …`).
@MainActor
final class OnboardingUITests: XCTestCase {
    private let app = XCUIApplication()
    private let remote = XCUIRemote.shared

    override func setUp() async throws {
        continueAfterFailure = false
    }

    // MARK: Parcours

    /// Démo : du premier écran jusque dans l'app, puis retour à l'accueil par la déconnexion.
    func testDemoRoundTrip() {
        app.launch()
        let demo = button("Essayer la démo")
        XCTAssert(demo.waitForExistence(timeout: 10))
        sleep(3)
        snap("01-serveur")
        moveFocus(to: demo)
        snap("02-serveur-focus-demo")
        remote.press(.select)

        let signOut = button("Se déconnecter")
        XCTAssert(signOut.waitForExistence(timeout: 15))
        sleep(1)
        snap("03-app-demo")
        moveFocus(to: signOut)
        remote.press(.select)
        XCTAssert(demo.waitForExistence(timeout: 10))
    }

    /// Le code d'appairage : la saisie, le clavier, et Menu qui ramène au choix du serveur.
    func testPairStep() {
        launch(step: "pair")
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
        launch(step: "login")
        XCTAssert(app.textFields["Nom d'utilisateur ou e-mail"].waitForExistence(timeout: 10))
        sleep(2)
        snap("20-connexion")
    }

    func testTwoFactorStep() {
        launch(step: "twoFactor")
        sleep(3)
        snap("30-double-authentification")
    }

    func testProfilesStep() {
        launch(step: "profiles")
        XCTAssert(button("Camille").waitForExistence(timeout: 10))
        sleep(2)
        snap("40-profils")
        remote.press(.right)
        sleep(1)
        snap("41-profils-focus-2")
    }

    // MARK: Outils

    private func launch(step: String) {
        app.launchArguments = ["-onboardingStep", step]
        app.launch()
    }

    /// Le bouton dont le libellé contient `text` (l'icône d'un bouton s'ajoute à son libellé).
    private func button(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private var focused: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    }

    /// Déplace le focus jusqu'à `target`, à la télécommande, dans la direction où il se trouve.
    private func moveFocus(to target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<15 {
            if target.hasFocus { return }
            let from = focused.frame, to = target.frame
            let dx = to.midX - from.midX, dy = to.midY - from.midY
            if abs(dy) > abs(dx) {
                remote.press(dy > 0 ? .down : .up)
            } else {
                remote.press(dx > 0 ? .right : .left)
            }
            usleep(400_000)
        }
        XCTFail("Focus jamais arrivé sur \(target)", file: file, line: line)
    }

    private func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
