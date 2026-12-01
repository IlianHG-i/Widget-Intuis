import Foundation

/// Bouton "Weekend" : coupe le chauffage du samedi 19h30 au dimanche 19h30 en modifiant le planning,
/// puis restaure exactement les plages d'origine au 2e appui.
enum Weekend {
    static let start = 5 * 1440 + 19 * 60 + 30   // samedi 19h30 (minutes depuis lundi 00:00)
    static let end = 6 * 1440 + 19 * 60 + 30     // dimanche 19h30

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

    /// Actif = aucune plage chauffante entre samedi 19h30 et dimanche 19h30.
    static func isActive(_ tt: [TimetableEntry], off: Int) -> Bool {
        guard !tt.isEmpty, zone(at: start, in: tt) == off else { return false }
        return tt.filter { $0.offset >= start && $0.offset < end }.allSatisfy { $0.zoneId == off }
    }

    static func apply(_ tt: [TimetableEntry], off: Int) -> (new: [TimetableEntry], backup: [TimetableEntry]) {
        let zoneEnd = zone(at: end, in: tt) ?? off
        let backup = sorted(tt).filter { $0.offset >= start && $0.offset <= end }
        let kept = tt.filter { !($0.offset >= start && $0.offset <= end) }
        return (normalize(kept + [TimetableEntry(zoneId: off, offset: start), TimetableEntry(zoneId: zoneEnd, offset: end)]), backup)
    }

    static func restore(_ tt: [TimetableEntry], backup: [TimetableEntry]) -> [TimetableEntry] {
        normalize(tt.filter { !($0.offset >= start && $0.offset <= end) } + backup)
    }

    /// Secours si la sauvegarde locale manque : on reprend les plages du vendredi pour samedi soir et dimanche.
    static func fallbackBackup(from tt: [TimetableEntry]) -> [TimetableEntry] {
        let fri = 4 * 1440
        let friday = sorted(tt).filter { $0.offset >= fri && $0.offset < fri + 1440 }
        let sat = friday.filter { $0.offset - fri >= 19 * 60 + 30 }.map { TimetableEntry(zoneId: $0.zoneId, offset: $0.offset + 1440) }
        let sun = friday.map { TimetableEntry(zoneId: $0.zoneId, offset: $0.offset + 2880) }.filter { $0.offset <= end }
        return sat + sun
    }
}
