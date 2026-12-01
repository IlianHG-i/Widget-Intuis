import Foundation

/// Etat persistant local (cache du dernier snapshot, onglet choisi, derniere erreur).
final class Store {
    static let shared = Store()
    private let d = UserDefaults.standard

    var snapshot: Snapshot? {
        get {
            guard let data = d.data(forKey: "snapshot") else { return nil }
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
            return try? dec.decode(Snapshot.self, from: data)
        }
        set {
            let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
            d.set(newValue.flatMap { try? enc.encode($0) }, forKey: "snapshot")
        }
    }

    /// "now" ou "planning"
    var tab: String {
        get { d.string(forKey: "tab") ?? "now" }
        set { d.set(newValue, forKey: "tab") }
    }

    var lastError: String? {
        get { d.string(forKey: "lastError") }
        set { d.set(newValue, forKey: "lastError") }
    }

    /// Tant que cette date n'est pas passee, le widget affiche l'etat local (optimiste) sans relire le serveur.
    var pendingUntil: Date {
        get { Date(timeIntervalSince1970: d.double(forKey: "pendingUntil")) }
        set { d.set(newValue.timeIntervalSince1970, forKey: "pendingUntil") }
    }

    /// Plages d'origine du planning remplacees par le mode Weekend (pour les restaurer).
    /// Valable uniquement si elle couvre la fenetre actuelle (depuis vendredi 19h30) : une sauvegarde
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

    var tokenData: Data? {
        get { d.data(forKey: "token") }
        set { d.set(newValue, forKey: "token") }
    }
}
