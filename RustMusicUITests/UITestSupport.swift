import XCTest

/// Ce que partagent les tests d'interface : lancer l'app, trouver un bouton, déplacer le focus à
/// la télécommande et garder des captures.
///
/// Les captures sont jointes au résultat du test, et écrites dans le dossier `SCREENSHOT_DIR`
/// s'il est donné (`TEST_RUNNER_SCREENSHOT_DIR=… xcodebuild test …`).
@MainActor
class RemoteTestCase: XCTestCase {
    let app = XCUIApplication()
    let remote = XCUIRemote.shared

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Lance l'app déconnectée (`-resetSession`), avec les arguments de débogage donnés.
    func launch(_ arguments: [String] = []) {
        app.launchArguments = ["-resetSession"] + arguments
        app.launch()
    }

    /// Le bouton dont le libellé contient `text` (l'icône d'un bouton s'ajoute à son libellé).
    func button(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// L'élément, de n'importe quel type, dont le libellé est exactement `text`.
    func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    var focused: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    }

    /// Déplace le focus jusqu'à `target`, à la télécommande : à la verticale d'abord, sauf si la
    /// cible est sur la même ligne. Un appui qui n'a rien déplacé fait essayer l'autre axe, mais
    /// jamais ← (au bord du contenu, ← ouvre la barre latérale).
    func moveFocus(to target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        var stuck = false
        for _ in 0..<20 {
            // Un menu (`Menu`) donne le focus à une vue de son bouton, au même cadre
            if target.hasFocus || (focused.exists && focused.frame == target.frame) { return }
            // Pendant une transition (barre latérale qui s'ouvre), rien n'a le focus un instant
            guard focused.waitForExistence(timeout: 3) else { continue }
            let from = focused.frame, to = target.frame
            let dx = to.midX - from.midX, dy = to.midY - from.midY
            let sameRow = from.minY < to.maxY && to.minY < from.maxY
            var vertical = !sameRow
            if stuck && (vertical ? dx > 1 : abs(dy) > 1) { vertical.toggle() }
            if vertical {
                remote.press(dy > 0 ? .down : .up)
            } else {
                remote.press(dx > 0 ? .right : .left)
            }
            usleep(400_000)
            stuck = focused.exists && focused.frame == from
        }
        snap("echec-focus")
        XCTFail("Focus jamais arrivé sur \(target) (focus sur \(focused))", file: file, line: line)
    }

    /// L'entrée de la barre latérale (une cellule, qui prend le focus) dont le libellé est `label`.
    func sidebarItem(_ label: String) -> XCUIElement {
        app.cells.containing(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Ouvre un onglet de la barre latérale : Menu y amène le focus (depuis la page de départ
    /// d'un onglet), puis on va jusqu'à lui.
    func openTab(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        // Menu quand la barre a déjà le focus quitterait l'app
        if focused.elementType != .cell { press(.menu) }
        let item = sidebarItem(label)
        XCTAssert(item.waitForExistence(timeout: 5), "Pas d'onglet \(label)", file: file, line: line)
        moveFocus(to: item, file: file, line: line)
        press(.select)
        sleep(3)
    }

    /// Lance la démo (avec les arguments de débogage `extra`) et attend l'accueil.
    func launchDemo(_ extra: [String] = [], file: StaticString = #filePath, line: UInt = #line) {
        launch(["-demo"] + extra)
        XCTAssert(button("Reprendre").waitForExistence(timeout: 45), "Accueil de la démo jamais affiché", file: file, line: line)
        sleep(2)
    }

    /// Appuie `count` fois sur un bouton de la télécommande, en laissant le focus se poser.
    func press(_ button: XCUIRemote.Button, _ count: Int = 1) {
        for _ in 0..<count {
            remote.press(button)
            usleep(500_000)
        }
    }

    func snap(_ name: String) {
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
