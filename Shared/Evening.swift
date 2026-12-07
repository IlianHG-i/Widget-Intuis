import Foundation

/// Bouton « Soir » du widget (la maison). Le planning fait par defaut :
///   17h30 -> 20h : zone « Soir » (15 °C partout)
///   20h  -> 22h : Comfort+ (18 °C)
/// Le bouton modifie le planning DU JOUR (comme le Weekend) : Comfort+ des 17h30 jusqu'a 22h.
/// Visible tout de suite dans l'appli Intuis, et le serveur l'applique meme si l'app du Mac est fermee.
/// Un second clic, ou la premiere relecture apres 22h (`Actions.cleanupEvening`), remet le planning normal.
enum Evening {
    static let startMinute = 17 * 60 + 30     // debut du creneau Soir
    static let comfortMinute = 20 * 60        // le planning passe a Comfort+ tout seul a 20h
    static let endHour = 22

    enum State { case off, on }

    /// Lundi = 0 ... dimanche = 6 (comme les offsets de la timetable).
    static func dayIndex(_ date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    /// 22h aujourd'hui ; nil si c'est deja passe (le bouton ne fait alors rien : la nuit reprend la main).
    static func end(after now: Date, calendar: Calendar = .current) -> Date? {
        guard let end = calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: now), end > now else { return nil }
        return end
    }

    /// Zone Comfort+ (par son nom, sinon une zone a 18 °C partout).
    static func comfortZone(_ zones: [Zone]) -> Zone? {
        zones.first { $0.name == "Comfort+" } ?? zones.first { !$0.temps.isEmpty && $0.temps.values.allSatisfy { $0 == 18 } }
    }

    static func soirZone(_ zones: [Zone]) -> Zone? { zones.first { $0.name == "Soir" } }

    /// Le jour est « force » : Comfort+ des 17h30 et plus d'entree a 20h (sinon deux zones identiques de suite).
    static func isOverridden(_ tt: [TimetableEntry], day: Int, comfort: Int) -> Bool {
        let base = day * 1440
        return tt.contains { $0.offset == base + startMinute && $0.zoneId == comfort }
            && !tt.contains { $0.offset == base + comfortMinute }
    }

    /// Planning avec le jour force en Comfort+ des 17h30 ; nil si ce jour n'a pas de creneau a 17h30 (Weekend actif...).
    static func overridden(_ tt: [TimetableEntry], day: Int, comfort: Int) -> [TimetableEntry]? {
        let base = day * 1440
        guard let soir = tt.first(where: { $0.offset == base + startMinute }), soir.zoneId != comfort else { return nil }
        var out = tt.filter { $0.offset != base + startMinute }
        out.append(TimetableEntry(zoneId: comfort, offset: base + startMinute))
        out.removeAll { $0.offset == base + comfortMinute && $0.zoneId == comfort }
        return out.sorted { $0.offset < $1.offset }
    }

    /// Planning normal du jour : Soir a 17h30, Comfort+ a 20h.
    static func restored(_ tt: [TimetableEntry], day: Int, comfort: Int, soir: Int) -> [TimetableEntry] {
        let base = day * 1440
        var out = tt.filter { $0.offset != base + startMinute && $0.offset != base + comfortMinute }
        out.append(TimetableEntry(zoneId: soir, offset: base + startMinute))
        out.append(TimetableEntry(zoneId: comfort, offset: base + comfortMinute))
        return out.sorted { $0.offset < $1.offset }
    }

    /// Allume = aujourd'hui est force et il n'est pas encore 22h.
    static func isOn(_ snap: Snapshot, now: Date, calendar: Calendar = .current) -> Bool {
        guard end(after: now, calendar: calendar) != nil, let comfort = comfortZone(snap.zones) else { return false }
        return isOverridden(snap.timetable, day: dayIndex(now, calendar: calendar), comfort: comfort.id)
    }

    static func state(_ snap: Snapshot?, now: Date) -> State {
        if let snap, isOn(snap, now: now) { return .on }
        return .off
    }
}
