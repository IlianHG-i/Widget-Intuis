import Foundation

/// Bouton « Soir » du widget (la maison). Le planning fait deja :
///   17h30 -> 20h : zone « Soir » (15 °C partout)
///   20h  -> 22h : Comfort+ (18 °C)
/// Le bouton force le Comfort+ (18 °C) de 17h30 a 22h :
///  - avant 17h30 : arme (le 18 °C demarre tout seul a 17h30, voir `Actions.applyArmedEvening`)
///  - de 17h30 a 22h : 18 °C tout de suite, en manuel jusqu'a 22h (le serveur repasse seul au planning ensuite)
///  - un clic sur un bouton arme ou allume l'annule (retour au planning)
enum Evening {
    static let temp = 18.0
    static let startMinute = 17 * 60 + 30     // debut du creneau Soir
    static let comfortMinute = 20 * 60        // le planning passe a 18 °C tout seul a 20h
    static let endHour = 22

    enum State { case off, armed, on }

    private static func at(minute: Int, on day: Date, _ calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day)
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// 17h30 aujourd'hui.
    static func start(on now: Date, calendar: Calendar = .current) -> Date? { at(minute: startMinute, on: now, calendar) }

    /// 22h aujourd'hui ; nil si c'est deja passe (le bouton ne fait alors rien : la nuit reprend la main).
    static func end(after now: Date, calendar: Calendar = .current) -> Date? {
        guard let end = at(minute: endHour * 60, on: now, calendar), end > now else { return nil }
        return end
    }

    /// Allume = toutes les pieces en manuel a 18 °C, finissant a 22h (a 2 min pres).
    static func isOn(_ snap: Snapshot, now: Date, calendar: Calendar = .current) -> Bool {
        guard !snap.rooms.isEmpty, let end = at(minute: endHour * 60, on: now, calendar) else { return false }
        for r in snap.rooms {
            guard r.mode == "manual", r.setpoint == temp, let t = r.endTime else { return false }
            if abs(t.timeIntervalSince(end)) >= 120 { return false }
        }
        return true
    }

    static func isArmed(now: Date, calendar: Calendar = .current) -> Bool {
        Store.shared.eveningArmedDay == dayKey(now, calendar: calendar) && end(after: now, calendar: calendar) != nil
    }

    static func state(_ snap: Snapshot?, now: Date) -> State {
        if let snap, isOn(snap, now: now) { return .on }
        return isArmed(now: now) ? .armed : .off
    }

    /// Plage 18 °C ajoutee par le bouton, a superposer au planning (fractions de la journee) ; nil si eteint.
    /// De 20h a 22h le planning est deja a 18 °C : seule la plage 17h30 -> 20h change (arme) ; allume, on va jusqu'a 22h.
    struct Overlay { var start: Double; var end: Double; var armed: Bool }

    static func overlay(_ snap: Snapshot?, now: Date, calendar: Calendar = .current) -> Overlay? {
        let st = state(snap, now: now)
        guard st != .off, let begin = start(on: now, calendar: calendar),
              let comfort = at(minute: comfortMinute, on: now, calendar),
              let finish = at(minute: endHour * 60, on: now, calendar) else { return nil }
        var from = begin
        if st == .on, let t = Store.shared.eveningOnAt, t > begin, t < finish { from = t }   // allume apres 17h30
        let to = st == .armed ? comfort : finish
        let day0 = calendar.startOfDay(for: now)
        func frac(_ d: Date) -> Double { d.timeIntervalSince(day0) / 86_400 }
        return Overlay(start: frac(from), end: frac(to), armed: st == .armed)
    }
}
