import SwiftUI

// MARK: - Écran

/// Ce que l'éditeur lit du serveur une fois : le vocabulaire des règles (et son menu des champs,
/// rangé une fois pour toutes) et la couleur du mix modifié.
private struct EditorData {
    var vocab: SmartVocabulary
    var fieldGroups: [MixFieldGroup]
    var color: String?

    init(vocab: SmartVocabulary, color: String?) {
        self.vocab = vocab
        fieldGroups = vocab.fieldGroups
        self.color = color
    }
}

/// Le choix ouvert en feuille : le champ ou l'opérateur d'un ingrédient.
private enum Picking: Identifiable, Hashable {
    case field(UUID)
    case op(UUID)

    var id: Self { self }
}

/// Créer ou modifier un de vos mix, à la télécommande : un nom, des ingrédients (champ et
/// opérateur choisis dans une liste, puis la valeur au clavier), « tous » ou « au moins un », la
/// taille du tirage. À droite, le nombre de titres qui suivent les ingrédients et un aperçu, mis à
/// jour pendant la saisie.
struct MixEditorScreen: View {
    var id: Int64?

    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm

    @State private var data: EditorData?
    @State private var loadError: String?
    @State private var attempt = 0
    /// La saisie ; le serveur ne la remplit qu'une fois.
    @State private var draft = MixDraft()
    @State private var filled = false
    @State private var count: Int64?
    @State private var preview: [Track] = []
    @State private var checking = false
    @State private var problem: String?
    @State private var saving = false
    @State private var picking: Picking?

    private var title: String { id == nil ? String(localized: "Nouveau mix") : String(localized: "Modifier le mix") }

    var body: some View {
        let rules = data.map { draft.rules($0.vocab) }
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                header
                if let data, let rules {
                    HStack(alignment: .top, spacing: 80) {
                        form(data, rules: rules)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        previewColumn(rules)
                            .frame(width: 660, alignment: .leading)
                    }
                } else if let loadError {
                    ErrorState(loadError) {
                        self.loadError = nil
                        attempt += 1
                    }
                } else {
                    CenteredProgress()
                }
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
        .task(id: attempt) { await load() }
        // Le compte et l'aperçu suivent la saisie (après une courte pause)
        .task(id: rules) { await check(rules) }
        .sheet(item: $picking) { p in
            if let data { picker(p, data) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupLabel(String(localized: "VOTRE MIX", comment: "Étiquette en capitales d'un mix créé par l'utilisateur"))
            Text(title)
                .rmStyle(.displaySmall)
                .foregroundStyle(rm.label)
            Text("Chaque jour, RustMusic tire au hasard des titres qui suivent vos ingrédients.")
                .rmStyle(.bodyMedium)
                .foregroundStyle(rm.secondary)
        }
    }

    // MARK: Formulaire

    @ViewBuilder
    private func form(_ data: EditorData, rules: SmartRules) -> some View {
        let vocab = data.vocab
        VStack(alignment: .leading, spacing: 44) {
            Field(text: Binding(get: { draft.name }, set: { draft.name = $0; problem = nil }), label: String(localized: "Nom du mix"))
                .focusSection()

            SettingsGroup(String(localized: "Ingrédients", comment: "Les règles qui choisissent les titres d'un mix")) {
                ForEach($draft.ingredients) { $ing in
                    IngredientRow(
                        ing: $ing, vocab: vocab, removable: draft.ingredients.count > 1,
                        onPickField: { picking = .field(ing.id) },
                        onPickOp: { picking = .op(ing.id) },
                        onRemove: {
                            let gone = ing.id
                            withAnimation { draft.ingredients.removeAll { $0.id == gone } }
                        }
                    )
                }
                SettingButton(String(localized: "Ajouter un ingrédient"), icon: "plus", titleColor: rm.accentText, action: {
                    withAnimation { draft.ingredients.append(Ingredient("genre", "contains")) }
                }) { _ in EmptyView() }
            }

            if draft.ingredients.count > 1 {
                VStack(alignment: .leading, spacing: 18) {
                    GroupLabel(String(localized: "Les titres doivent suivre"))
                        .padding(.leading, 30)
                    SortPills(options: ["all", "any"], selection: $draft.match) {
                        $0 == "all" ? String(localized: "Tous les ingrédients") : String(localized: "Au moins un", comment: "Les titres doivent suivre au moins un des ingrédients")
                    }
                }
            }

            VStack(alignment: .leading, spacing: 18) {
                GroupLabel(String(localized: "Taille du tirage"))
                    .padding(.leading, 30)
                SortPills(options: draft.sizes, selection: $draft.size) {
                    $0 == mixAllTracks ? String(localized: "Tous", comment: "Taille du tirage : tous les titres qui suivent les ingrédients") : String(localized: "\($0) titres")
                }
            }

            VStack(alignment: .leading, spacing: 18) {
                if let problem {
                    Text(problem)
                        .rmStyle(.bodySmall)
                        .foregroundStyle(rm.danger)
                        .padding(.leading, 30)
                }
                PrimaryButton(id == nil ? String(localized: "Créer le mix") : String(localized: "Enregistrer"), icon: "checkmark", busy: saving) { save(rules) }
            }
            // Toute la largeur : ↓ depuis n'importe quelle pastille de taille y arrive
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
        }
    }

    // MARK: Aperçu

    private func previewColumn(_ rules: SmartRules) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupLabel(String(localized: "Aperçu"))
                .padding(.leading, 26)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(mixPreviewHeadline(hasRules: !rules.rules.isEmpty, count: count))
                        .rmStyle(.titleSmall)
                        .foregroundStyle(rm.label)
                        .fixedSize(horizontal: false, vertical: true)
                    if let count, count > 0 {
                        Text(mixDrawLine(size: draft.size, count: count))
                            .rmStyle(.bodySmall)
                            .foregroundStyle(rm.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if checking { ProgressView().tint(rm.accent) }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 8)
            VStack(spacing: 4) {
                ForEach(Array(preview.enumerated()), id: \.offset) { i, t in
                    TrackRow(track: t) { player.play(preview, startIndex: i) }
                }
            }
            .focusSection()
        }
    }

    // MARK: Choix du champ et de l'opérateur

    @ViewBuilder
    private func picker(_ p: Picking, _ data: EditorData) -> some View {
        switch p {
        case .field(let ingID):
            let selected = draft.ingredients.first { $0.id == ingID }?.field
            PlayerSheet(icon: "line.3.horizontal.decrease", title: String(localized: "Ingrédient")) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 34) {
                        ForEach(data.fieldGroups, id: \.title) { group in
                            SettingsGroup(group.title) {
                                ForEach(group.fields, id: \.key) { f in
                                    ChoiceRow(f.displayLabel, selected: f.key == selected) {
                                        draft.pick(field: f.key, for: ingID, vocab: data.vocab)
                                        picking = nil
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 20)
                }
                .scrollClipDisabled()
            }
        case .op(let ingID):
            let ing = draft.ingredients.first { $0.id == ingID }
            let ops = data.vocab.operators(ing?.field ?? "")
            PlayerSheet(
                icon: "equal", title: String(localized: "Condition", comment: "Menu de l'opérateur d'un ingrédient (contient, est, entre…)"),
                subtitle: ing.flatMap { data.vocab.field($0.field)?.displayLabel }
            ) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(ops, id: \.key) { op in
                            ChoiceRow(op.displayLabel, selected: op.key == ing?.op) {
                                draft.pick(op: op, for: ingID)
                                picking = nil
                            }
                        }
                    }
                    .padding(.vertical, 20)
                }
                .scrollClipDisabled()
            }
        }
    }

    // MARK: Serveur

    private func load() async {
        do {
            let vocab = try await repository.smartVocabulary()
            var name = ""
            var color: String?
            var rules: SmartRules?
            if let id {
                async let mixes = repository.customMixes()
                async let r = repository.mixRules(id)
                let mix = (try await mixes).first { $0.id == id }
                name = mix?.name ?? ""
                color = mix?.color
                rules = try await r
            }
            data = EditorData(vocab: vocab, color: color)
            guard !filled else { return }
            filled = true
            draft = MixDraft(name: name, rules: rules)
        } catch {
            if !error.isCancellation { loadError = error.readable }
        }
    }

    private func check(_ rules: SmartRules?) async {
        guard let rules else { return }
        if rules.rules.isEmpty {
            count = nil
            preview = []
            problem = nil
            checking = false
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        checking = true
        // Une saisie plus récente a relancé la vérification : c'est elle qui tient l'indicateur
        // (et l'éteint, même si ses règles sont vides)
        defer { if !Task.isCancelled { checking = false } }
        do {
            async let n = repository.countRules(rules)
            async let p = repository.previewRules(rules)
            let (total, tracks) = try await (n, p)
            // Réponse arrivée juste après une nouvelle saisie : elle n'écrase pas la suivante
            guard !Task.isCancelled else { return }
            count = total
            preview = Array(tracks.prefix(5))
            problem = nil
        } catch {
            guard !error.isCancellation, !Task.isCancelled else { return }
            count = nil
            preview = []
            problem = error.readable
        }
    }

    private func save(_ rules: SmartRules?) {
        guard let rules, !saving else { return }
        if let p = draft.problem(rules) {
            problem = p
            return
        }
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        saving = true
        Task {
            do {
                try await repository.saveMix(id: id, name: name, color: data?.color ?? "#a855f7", rules: rules)
                nav.show(id == nil ? String(localized: "Mix « \(name) » créé") : String(localized: "Mix modifié"))
                nav.back()
            } catch {
                if !error.isCancellation { problem = error.readable }
            }
            saving = false
        }
    }
}

// MARK: - Ingrédients

/// Un ingrédient : le champ et l'opérateur en pastilles (chacune ouvre sa liste), puis la ou les
/// valeurs au clavier, et la croix pour le retirer.
private struct IngredientRow: View {
    @Binding var ing: Ingredient
    var vocab: SmartVocabulary
    var removable: Bool
    var onPickField: () -> Void
    var onPickOp: () -> Void
    var onRemove: () -> Void
    @Environment(\.palette) private var rm

    var body: some View {
        Group {
            if let raw = ing.raw {
                HStack(spacing: 26) {
                    SettingIcon("square.3.layers.3d")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Groupe de \(raw.rules?.count ?? 0) règles", comment: "Un groupe de règles créé sur l'application de bureau ; %lld : son nombre de règles")
                            .rmStyle(.bodyLarge)
                            .foregroundStyle(rm.label)
                        Text("Créé sur le bureau, gardé tel quel")
                            .rmStyle(.bodySmall)
                            .foregroundStyle(rm.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if removable { remove }
                }
            } else {
                fields
            }
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 22)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 24))
        .focusSection()
    }

    private var fields: some View {
        let field = vocab.field(ing.field)
        let ops = vocab.operators(ing.field)
        let op = ops.first { $0.key == ing.op }
        let arity = op?.arity ?? 1
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                ChipButton(text: field?.displayLabel ?? ing.field, accent: true, label: String(localized: "Ingrédient"), action: onPickField)
                ChipButton(text: op?.displayLabel ?? ing.op, accent: false, label: String(localized: "Condition", comment: "Menu de l'opérateur d'un ingrédient (contient, est, entre…)"), action: onPickOp)
                Spacer(minLength: 0)
                if removable { remove }
            }
            if arity > 0 {
                let numeric = field?.kind == "number" || ["in_last", "not_in_last", "in_top_played"].contains(ing.op)
                let keyboard: UIKeyboardType = numeric ? .numbersAndPunctuation : .default
                if arity == 2 {
                    HStack(spacing: 24) {
                        Field(text: $ing.a, label: String(localized: "De", comment: "Borne basse d'un intervalle (de … à …)"), keyboard: keyboard)
                        Field(text: $ing.b, label: String(localized: "À", comment: "Borne haute d'un intervalle (de … à …)"), keyboard: keyboard)
                    }
                } else {
                    Field(text: $ing.a, label: hint(field), keyboard: keyboard)
                }
            }
        }
    }

    private var remove: some View {
        IconButton(symbol: "xmark", label: String(localized: "Retirer l'ingrédient"), action: onRemove)
    }

    private func hint(_ field: SmartField?) -> String {
        if ["in_last", "not_in_last"].contains(ing.op) { return String(localized: "Nombre de jours") }
        if ing.op == "in_top_played" { return String(localized: "Nombre de titres", comment: "Champ de saisie : un nombre de titres") }
        if field?.kind == "date" { return String(localized: "AAAA-MM-JJ", comment: "Format de date attendu par le serveur (année-mois-jour) : seules les lettres se traduisent") }
        return field?.displayLabel ?? String(localized: "Valeur", comment: "Champ de saisie de la valeur d'un ingrédient")
    }
}

/// Pastille qui ouvre une liste de choix : le champ (couleur d'accent) ou l'opérateur.
private struct ChipButton: View {
    var text: String
    var accent: Bool
    var label: String
    var action: () -> Void
    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                let fg: Color = focused ? .nightInk : (accent ? rm.accentText : rm.soft)
                HStack(spacing: 10) {
                    Text(text)
                        .rmStyle(.labelLarge)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 20, weight: .bold))
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 30)
                .frame(height: 68)
                .background(focused ? Color.softWhite : (accent ? rm.accentSoft : .white.opacity(0.08)), in: Capsule())
                .focusLift(focused, scale: 1.06)
            }
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityLabel(label)
        .accessibilityValue(text)
    }
}
