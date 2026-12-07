import Foundation

/// Bouton « Soir » du widget : « je suis la ce soir ».
/// Allume : toutes les pieces a 18 °C en manuel jusqu'a 22h (le serveur repasse seul au planning ensuite).
/// Eteint : retour au planning (15 °C des 17h30 d'apres la zone « Soir »).
enum Evening {
    static let temp = 18.0
    static let endHour = 22

    private static func endOfEvening(on day: Date, _ calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: day)
    }

    /// 22h aujourd'hui ; nil si c'est deja passe (le bouton ne fait alors rien : la nuit reprend la main).
    static func end(after now: Date, calendar: Calendar = .current) -> Date? {
        guard let end = endOfEvening(on: now, calendar), end > now else { return nil }
        return end
    }

    /// Allume = toutes les pieces en manuel a 18 °C, finissant a 22h (a 2 min pres).
    static func isOn(_ snap: Snapshot, now: Date, calendar: Calendar = .current) -> Bool {
        guard !snap.rooms.isEmpty, let end = endOfEvening(on: now, calendar) else { return false }
        for r in snap.rooms {
            guard r.mode == "manual", r.setpoint == temp, let t = r.endTime else { return false }
            if abs(t.timeIntervalSince(end)) >= 120 { return false }
        }
        return true
    }
}
