import Foundation

/// Etat persistant local (cache du dernier snapshot, onglet choisi, derniere erreur).
final class Store {
    static let shared = Store()
    private let d = UserDefaults.standard

    /// Publiee a chaque ecriture (releve, onglet, erreur) : le panneau du bureau se redessine alors, sans sondage.
    static let didChange = Notification.Name("IntuisStoreDidChange")
    private func changed() { NotificationCenter.default.post(name: Self.didChange, object: nil) }

    // Le JSON du releve n'est decode que s'il a change (avant : a chaque image du panneau).
    private let cacheLock = NSLock()
    private var cachedData: Data?
    private var cachedSnapshot: Snapshot?

    var snapshot: Snapshot? {
        get {
            guard let data = d.data(forKey: "snapshot") else { return nil }
            cacheLock.lock(); defer { cacheLock.unlock() }
            if let c = cachedSnapshot, cachedData == data { return c }
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
            let snap = try? dec.decode(Snapshot.self, from: data)
            cachedData = data; cachedSnapshot = snap
            return snap
        }
        set {
            let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
            d.set(newValue.flatMap { try? enc.encode($0) }, forKey: "snapshot")
            changed()
        }
    }

    /// Dernier releve de consommation (hier et aujourd'hui, par heure) et son heure de lecture.
    struct EnergyCache: Codable {
        var fetchedAt: Date
        var buckets: [EnergyBucket]
    }

    var energyCache: EnergyCache? {
        get {
            guard let data = d.data(forKey: "energy") else { return nil }
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
            return try? dec.decode(EnergyCache.self, from: data)
        }
        set {
            let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
            d.set(newValue.flatMap { try? enc.encode($0) }, forKey: "energy")
            changed()
        }
    }

    var energy: [EnergyBucket] { energyCache?.buckets ?? [] }

    /// "now", "planning" ou "energy"
    var tab: String {
        get { d.string(forKey: "tab") ?? "now" }
        set { d.set(newValue, forKey: "tab"); changed() }
    }

    var lastError: String? {
        get { d.string(forKey: "lastError") }
        set { d.set(newValue, forKey: "lastError"); changed() }
    }

    /// Tant que cette date n'est pas passee, le widget affiche l'etat local (optimiste) sans relire le serveur.
    var pendingUntil: Date {
        get { Date(timeIntervalSince1970: d.double(forKey: "pendingUntil")) }
        set { d.set(newValue.timeIntervalSince1970, forKey: "pendingUntil") }
    }

    /// Plages d'origine du planning remplacees par le mode Weekend (pour les restaurer).
    /// Valable uniquement si elle couvre la fenetre actuelle (depuis vendredi 17h30) : une sauvegarde
    /// d'une ancienne version (fenetre plus courte) est ignoree et remplacee par le plan de secours.
    var weekendBackup: [TimetableEntry]? {
        get {
            guard d.integer(forKey: "weekendBackupStart") == Weekend.fridayStart,
                  let data = d.data(forKey: "weekendBackup") else { return nil }
            return try? JSONDecoder().decode([TimetableEntry].self, from: data)
        }
        set {
            d.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "weekendBackup")
            d.set(newValue == nil ? 0 : Weekend.fridayStart, forKey: "weekendBackupStart")
        }
    }

    /// Bouton « Soir » arme : jour concerne (« yyyy-MM-dd »). Les pieces passent a 18 °C a 20h ce jour-la.
    var eveningArmedDay: String? {
        get { d.string(forKey: "eveningArmedDay") }
        set { d.set(newValue, forKey: "eveningArmedDay"); changed() }
    }

    /// Moment ou le bouton « Soir » a ete allume (pour dessiner la plage 18 °C dans le planning).
    var eveningOnAt: Date? {
        get { d.object(forKey: "eveningOnAt") == nil ? nil : Date(timeIntervalSince1970: d.double(forKey: "eveningOnAt")) }
        set { d.set(newValue?.timeIntervalSince1970, forKey: "eveningOnAt") }
    }

    var tokenData: Data? {
        get { d.data(forKey: "token") }
        set { d.set(newValue, forKey: "token") }
    }
}
