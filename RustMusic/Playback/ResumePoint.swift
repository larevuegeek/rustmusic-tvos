import Foundation

/// Garde sur l'iPhone la file en cours, le morceau joué et sa position, à chaque changement de
/// morceau, de file, de lecture/pause et à chaque saut (et tout de suite quand l'app passe en
/// arrière-plan). La reprise au lancement repart exactement de là, et la file sert aussi hors ligne.
final class ResumePoint {
    private let local: LocalOutput
    private let repository: Repository

    /// La file déjà gardée (son numéro de version) et la part gardée de celle-ci (les longues files
    /// sont coupées autour du morceau en cours).
    private var savedQueueVersion = -1
    private var savedWindow: Range<Int> = 0 ..< 0
    private var pendingQueue: [Track]?
    private var task: Task<Void, Never>?
    /// Les écritures, une à la fois : la dernière position demandée est bien celle qui reste.
    private let writes = DispatchQueue(label: "rustmusic.resume-point", qos: .utility)

    init(local: LocalOutput, repository: Repository) {
        self.local = local
        self.repository = repository
    }

    /// Le point de reprise, ou rien si la file est vide. La file est remise à garder
    /// (`pendingQueue`) quand elle change, ou quand le morceau en cours sort de la part déjà
    /// gardée ; l'index du point est celui de cette part.
    private func snapshot() -> PlaybackPoint? {
        let queue = local.queue
        guard let current = queue.current else { return nil }
        let index = queue.index
        if local.queueVersion != savedQueueVersion || !savedWindow.contains(index) {
            savedQueueVersion = local.queueVersion
            savedWindow = queueWindow(size: queue.count, index: index)
            pendingQueue = Array(queue.tracks[savedWindow])
        }
        return PlaybackPoint(path: current.path, index: index - savedWindow.lowerBound, positionMs: Int64(local.position * 1000))
    }

    /// Garde le point de reprise après un court instant (plusieurs changements d'affilée n'écrivent
    /// qu'une fois).
    func save() {
        guard let point = snapshot() else { return }
        // Relevé ici et non à l'écriture : le profil a pu changer entre-temps
        let profil = repository.profil
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled else { return }
            let toSave = self.pendingQueue
            self.pendingQueue = nil
            let repository = self.repository
            self.writes.async {
                if let toSave { repository.saveQueue(toSave, profil: profil) }
                repository.savePlaybackPoint(point, profil: profil)
            }
        }
    }

    /// La file va être vidée (déconnexion, changement de profil) : la position quittée est gardée
    /// pour le profil encore actif, et la file suivante repart de zéro.
    func close() {
        flush()
        pendingQueue = nil
        savedQueueVersion = -1
    }

    /// L'app passe en arrière-plan (ou va être fermée) : dernière position gardée tout de suite,
    /// après les écritures déjà en route.
    func flush() {
        task?.cancel()
        task = nil
        guard let point = snapshot() else { return }
        let toSave = pendingQueue
        pendingQueue = nil
        let profil = repository.profil
        writes.sync {
            if let toSave { repository.saveQueue(toSave, profil: profil) }
            repository.savePlaybackPoint(point, profil: profil)
        }
    }
}
