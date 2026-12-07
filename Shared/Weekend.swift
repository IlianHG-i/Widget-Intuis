import Foundation

/// Bouton "Weekend" a 3 etats, en modifiant le planning :
///  0 = planning normal
///  1 = plus de chauffage du samedi 17h30 au dimanche 17h30
///  2 = plus de chauffage du vendredi 17h30 au dimanche 17h30
/// 17h30 = debut du creneau « Soir » du planning (sinon il resterait un bout de soiree a 15 °C avant la coupure).
/// Un clic passe a l'etat suivant ; apres l'etat 2 on restaure exactement les plages d'origine.
enum Weekend {
    static let eveningStart = 17 * 60 + 30                // 17h30, minutes depuis minuit
    static let fridayStart = 4 * 1440 + eveningStart      // vendredi 17h30 (minutes depuis lundi 00:00)
    static let saturdayStart = 5 * 1440 + eveningStart    // samedi 17h30
    static let end = 6 * 1440 + eveningStart              // dimanche 17h30

    static func start(forLevel level: Int) -> Int { level >= 2 ? fridayStart : saturdayStart }

    /// Zone "eteinte" : celle nommee Absent, sinon la plus froide.
    static func offZoneId(_ zones: [Zone]) -> Int? {
        if let z = zones.first(where: { $0.name.lowercased() == "absent" }) { return z.id }
        func avg(_ z: Zone) -> Double { z.temps.isEmpty ? 99 : z.temps.values.reduce(0, +) / Double(z.temps.count) }
        return zones.min { avg($0) < avg($1) }?.id
    }

    private static func sorted(_ tt: [TimetableEntry]) -> [TimetableEntry] { tt.sorted { $0.offset < $1.offset } }

    static func zone(at minute: Int, in tt: [TimetableEntry]) -> Int? {
        let s = sorted(tt)
        return (s.last(where: { $0.offset <= minute }) ?? s.last)?.zoneId
    }

    /// Le serveur refuse deux zones identiques consecutives.
    static func normalize(_ tt: [TimetableEntry]) -> [TimetableEntry] {
        var out: [TimetableEntry] = []
        for e in sorted(tt) where out.last?.zoneId != e.zoneId { out.append(e) }
        return out
    }

    private static func isOff(from start: Int, _ tt: [TimetableEntry], off: Int) -> Bool {
        guard !tt.isEmpty, zone(at: start, in: tt) == off else { return false }
        return tt.filter { $0.offset >= start && $0.offset < end }.allSatisfy { $0.zoneId == off }
    }

    /// Etat actuel deduit du planning (0, 1 ou 2).
    static func level(_ tt: [TimetableEntry], off: Int) -> Int {
        if isOff(from: fridayStart, tt, off: off) { return 2 }
        if isOff(from: saturdayStart, tt, off: off) { return 1 }
        return 0
    }

    /// Plages d'origine a conserver (toute la fenetre vendredi 17h30 -> dimanche 17h30).
    static func backup(of tt: [TimetableEntry]) -> [TimetableEntry] {
        sorted(tt).filter { $0.offset >= fridayStart && $0.offset <= end }
    }

    /// Coupe le chauffage a partir de l'etat `level` (1 ou 2).
    static func apply(_ tt: [TimetableEntry], off: Int, level: Int) -> [TimetableEntry] {
        let start = start(forLevel: level)
        let zoneEnd = zone(at: end, in: tt) ?? off
        let kept = tt.filter { !($0.offset >= start && $0.offset <= end) }
        return normalize(kept + [TimetableEntry(zoneId: off, offset: start), TimetableEntry(zoneId: zoneEnd, offset: end)])
    }

    static func restore(_ tt: [TimetableEntry], backup: [TimetableEntry]) -> [TimetableEntry] {
        normalize(tt.filter { !($0.offset >= fridayStart && $0.offset <= end) } + backup)
    }

    /// Secours si la sauvegarde locale manque : on reprend les plages du vendredi pour vendredi soir, samedi et dimanche.
    static func fallbackBackup(from tt: [TimetableEntry]) -> [TimetableEntry] {
        let fri = 4 * 1440
        let friday = sorted(tt).filter { $0.offset >= fri && $0.offset < fri + 1440 }
        let eveningToday = friday.filter { $0.offset - fri >= eveningStart }
        let sat = friday.map { TimetableEntry(zoneId: $0.zoneId, offset: $0.offset + 1440) }
        let sun = friday.map { TimetableEntry(zoneId: $0.zoneId, offset: $0.offset + 2880) }.filter { $0.offset <= end }
        return eveningToday + sat + sun
    }
}
