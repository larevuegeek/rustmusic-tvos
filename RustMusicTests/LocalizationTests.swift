import CoreText
import Foundation
import Testing
@testable import RustMusic

/// Le catalogue de textes (Localizable.xcstrings) : pluriels français, et chaque langue présente.
@MainActor
struct LocalizationTests {
    /// Le paquet d'une langue de l'app (en.lproj…), pour lire ses textes quelle que soit celle du test.
    private func bundle(_ language: String) throws -> Bundle {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }

    @Test func `le français accorde au singulier pour 0 et 1`() throws {
        let fr = try bundle("fr")
        #expect(String(localized: "\(0) titres", bundle: fr) == "0 titre")
        #expect(String(localized: "\(1) titres", bundle: fr) == "1 titre")
        #expect(String(localized: "\(2) titres", bundle: fr) == "2 titres")
        #expect(String(localized: "\(1) raccourcis masqués", bundle: fr) == "1 raccourci masqué")
    }

    @Test func `un pluriel avec un second argument garde les deux`() throws {
        let fr = try bundle("fr")
        let name = "Soirée"
        #expect(String(localized: "\(1) titres gardés dans « \(name) »", bundle: fr) == "1 titre gardé dans « Soirée »")
        #expect(String(localized: "\(3) titres gardés dans « \(name) »", bundle: fr) == "3 titres gardés dans « Soirée »")
    }

    @Test(arguments: ["fr", "en", "es", "de", "it", "ru"])
    func `chaque langue est livrée avec l'app`(language: String) throws {
        let b = try bundle(language)
        // Un texte de l'app, traduit (en français : le texte lui-même)
        let text = String(localized: "Bibliothèque", bundle: b)
        #expect(!text.isEmpty)
        if language != "fr" { #expect(text != "Bibliothèque") }
    }

    @Test(arguments: [(1, "1 трек"), (3, "3 трека"), (5, "5 треков"), (11, "11 треков"), (21, "21 трек"), (22, "22 трека")])
    func `le russe accorde selon ses trois formes`(count: Int, expected: String) throws {
        // La région choisit la règle du pluriel, le catalogue ses formes
        #expect(String(localized: "\(count) titres", bundle: try bundle("ru"), locale: Locale(identifier: "ru_RU")) == expected)
    }

    @Test func `le russe garde le second argument d'un pluriel, et ses unités`() throws {
        let ru = try bundle("ru")
        let name = "Вечер"
        #expect(String(localized: "\(3) titres gardés dans « \(name) »", bundle: ru, locale: Locale(identifier: "ru_RU")) == "3 трека сохранено в «Вечер»")
        #expect(bitsLabel(24, language: "ru") == "24 бит")
        #expect(bitrateLabel(320_000, language: "ru") == "320 кбит/с")
        #expect(khzLabel(96_000, language: "ru") == "96 кГц")
        #expect(bitsLabel(16, language: "fr") == "16 bit" && bitsLabel(1) == nil)
    }

    /// Les textes à arguments d'une langue : « %@ » et « %lld », par position.
    private func texts(_ language: String) throws -> [String: String] {
        let url = try #require(try bundle(language).url(forResource: "Localizable", withExtension: "strings"))
        return try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String])
    }

    private func arguments(_ text: String) -> [String] {
        var next = 0
        return text.matches(of: /%(?:(\d+)\$)?(@|lld|%)/).compactMap { m in
            if m.2 == "%" { return nil }
            next += 1
            return "\(m.1.map(String.init) ?? "\(next)")\(m.2)"
        }.sorted()
    }

    @Test(arguments: ["en", "es", "de", "it", "ru"])
    func `aucun texte ne manque, et chacun garde ses arguments`(language: String) throws {
        // Un texte français identique à sa clé n'est pas livré : la clé en tient lieu
        var french = try texts("fr")
        for l in ["en", "es", "de", "it", "ru"] {
            for key in try texts(l).keys where french[key] == nil { french[key] = key }
        }
        #expect(french.count > 400)
        let other = try texts(language)
        let plurals = try #require(try bundle(language).url(forResource: "Localizable", withExtension: "stringsdict"))
        let accorded = try #require(NSDictionary(contentsOf: plurals) as? [String: Any])
        for (key, text) in french {
            guard let translated = other[key] else {
                #expect(accorded[key] != nil, "\(key)")
                continue
            }
            #expect(!translated.isEmpty)
            #expect(arguments(translated) == arguments(text), "\(key)")
        }
    }

    @Test func `le russe a ses quatre formes partout`() throws {
        let url = try #require(try bundle("ru").url(forResource: "Localizable", withExtension: "stringsdict"))
        let plurals = try #require(NSDictionary(contentsOf: url) as? [String: [String: Any]])
        #expect(plurals.count >= 15)
        for (key, entry) in plurals {
            for case let forms as [String: String] in entry.values {
                #expect(Set(["one", "few", "many", "other"]).isSubset(of: forms.keys), "\(key)")
            }
        }
    }

    /// Deux couleurs du même nom : VoiceOver ne les distingue plus.
    @Test(arguments: ["fr", "en", "es", "de", "it", "ru"])
    func `chaque couleur a son nom`(language: String) throws {
        let all = try texts(language)
        let names = ["Vert", "Sarcelle", "Cyan", "Bleu ciel", "Bleu", "Indigo", "Violet", "Fuchsia", "Rose", "Framboise", "Rouge", "Orange", "Ambre", "Jaune", "Citron vert"]
        #expect(names.count == accentPresets.count)
        if language != "fr" { #expect(names.allSatisfy { all[$0] != nil }) }
        #expect(Set(names.map { all[$0] ?? $0 }).count == names.count)
    }

    @Test func `les polices du russe ont le cyrillique`() throws {
        for family in [RMFamily.brand, .mono] {
            let font = CTFontCreateWithName(family.rawValue as CFString, 17, nil)
            #expect(CTFontCopyPostScriptName(font) as String == family.rawValue)
            let letters = Array("ЩжыёЪ№".utf16)
            var glyphs = [CGGlyph](repeating: 0, count: letters.count)
            #expect(CTFontGetGlyphsForCharacters(font, letters, &glyphs, letters.count), "\(family)")
        }
    }

    /// Les intitulés des mix arrivent en français du serveur : l'app les traduit par leur clé.
    @Test func `les ingrédients des mix sont traduits par leur clé`() throws {
        let fr = try bundle("fr")
        let en = try bundle("en")
        #expect(String(localized: "rule.field.track_number", bundle: fr) == "N° de piste")
        #expect(String(localized: "rule.field.track_number", bundle: en) == "Track number")
        #expect(String(localized: "rule.op.in_top_played", bundle: en) == "among the N most played")
        #expect(SmartField(key: "inconnu", kind: "text", label: "Venu du serveur").displayLabel == "Venu du serveur")
    }
}
