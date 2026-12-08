import XCTest

/// Les mix : les tirages sur les cartes, l'éditeur (nom, ingrédient, aperçu, enregistrement) et
/// le menu d'un mix créé.
final class MixesUITests: RemoteTestCase {
    /// Le champ de texte dont le libellé est `label`.
    private func textField(_ label: String) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Saisit `text` dans un champ : il ouvre le clavier de tvOS, Menu le referme.
    private func type(_ text: String, in field: XCUIElement) {
        XCTAssert(field.waitForExistence(timeout: 5), "Pas de champ \(field)")
        moveFocus(to: field)
        press(.select)
        sleep(2)
        app.typeText(text)
        press(.menu)
        sleep(1)
    }

    func testCreateMix() {
        launchDemo()
        openTab("Mix")
        sleep(2)
        snap("96-mix-tirages")

        moveFocus(to: button("Créer un mix"))
        press(.select)
        XCTAssert(textField("Nom du mix").waitForExistence(timeout: 10), "Éditeur jamais ouvert")
        snap("97-editeur")

        type("Nuits calmes", in: textField("Nom du mix"))
        type("Ambient", in: textField("Genre"))
        let headline = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "suivent ces ingrédients")).firstMatch
        XCTAssert(headline.waitForExistence(timeout: 10), "Aperçu jamais calculé")
        snap("98-editeur-apercu")

        // Le choix du champ, en feuille
        moveFocus(to: button("Ingrédient"))
        press(.select)
        XCTAssert(element("Vos écoutes".uppercased()).waitForExistence(timeout: 5), "Liste des champs jamais ouverte")
        snap("99-editeur-champs")
        press(.menu)
        sleep(1)

        moveFocus(to: button("Créer le mix"))
        press(.select)
        let created = element("Nuits calmes")
        XCTAssert(created.waitForExistence(timeout: 10), "Mix créé absent des mix")
        sleep(2)
        snap("100-mix-cree")

        moveFocus(to: app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Nuits calmes")).firstMatch)
        remote.press(.select, forDuration: 1.5)
        XCTAssert(element("Modifier le mix").waitForExistence(timeout: 5), "Pas de menu sur le mix créé")
        XCTAssert(element("Supprimer le mix").exists)
        snap("101-mix-menu")
        press(.menu)
    }
}
