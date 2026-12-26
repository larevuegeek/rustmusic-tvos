import SwiftUI

/// Un profil en cours de modification : son nom, sa couleur, et ce qui le représente (sa photo, une
/// icône ou son initiale). Rien ne part au serveur avant `save`.
struct ProfileDraft: Equatable {
    let profil: Profil
    var name: String
    var color: String
    /// L'icône choisie ; nil : l'initiale du nom (ou la photo, si `keepsAvatar`).
    private(set) var icon: String?
    /// La photo (ou l'avatar du bureau) d'origine reste ; choisir une icône ou l'initiale la retire.
    private(set) var keepsAvatar: Bool

    init(_ profil: Profil) {
        self.profil = profil
        name = profil.name
        color = profil.color
        icon = profil.icon
        keepsAvatar = profil.hasAvatar
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var isValid: Bool { profileNameLength.contains(trimmed.count) }

    /// La photo sera retirée du serveur à l'enregistrement.
    var removesAvatar: Bool { profil.hasAvatar && !keepsAvatar }

    /// Le profil tel qu'il sera.
    var preview: Profil {
        var p = profil
        p.name = trimmed; p.color = color; p.icon = icon
        if removesAvatar { p.avatar = nil }
        return p
    }

    mutating func choose(icon: String?) {
        self.icon = icon
        keepsAvatar = false
    }

    mutating func chooseAvatar() {
        icon = profil.icon
        keepsAvatar = true
    }

    func save(_ repository: Repository) async throws {
        try await repository.updateProfil(profil.id, name: trimmed, color: color, icon: icon, removePhoto: removesAvatar)
    }
}

/// Ce qu'on peut choisir pour représenter un profil.
enum ProfileFaceChoice: Hashable, Identifiable {
    case avatar, letter, icon(String)

    var id: Self { self }

    static func all(for profil: Profil) -> [ProfileFaceChoice] {
        (profil.hasAvatar ? [.avatar] : []) + [.letter] + profileIcons.map { .icon($0.id) }
    }

    var label: String {
        switch self {
        case .avatar: String(localized: "Photo actuelle", comment: "Profil : garder la photo envoyée au serveur")
        case .letter: String(localized: "Initiale du nom", comment: "Profil : montrer la première lettre du nom plutôt qu'une icône")
        case .icon(let id):
            String(localized: "Icône \((profileIcons.firstIndex { $0.id == id } ?? 0) + 1)", comment: "Profil : le numéro d'une des icônes proposées")
        }
    }
}

extension ProfileDraft {
    /// Le choix en cours.
    var face: ProfileFaceChoice {
        get {
            if keepsAvatar { return .avatar }
            return icon.map { .icon($0) } ?? .letter
        }
        set {
            switch newValue {
            case .avatar: chooseAvatar()
            case .letter: choose(icon: nil)
            case .icon(let id): choose(icon: id)
            }
        }
    }
}
