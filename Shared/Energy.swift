import Foundation

/// Pas des mesures de consommation proposees par l'API (`gethomemeasure`).
enum EnergyScale: String {
    case halfHour = "30min", hour = "1hour", day = "1day"

    var step: TimeInterval {
        switch self { case .halfHour: 1800; case .hour: 3600; case .day: 86_400 }
    }

    /// Debut de la premiere tranche : aligne sur une frontiere (minuit pour les jours), sinon les tranches sont decalees.
    func alignedStart(_ date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .day: return calendar.startOfDay(for: date)
        default:
            let t = date.timeIntervalSince1970
            return Date(timeIntervalSince1970: (t / step).rounded(.down) * step)
        }
    }
}

/// Consommation electrique d'une piece sur une tranche de temps, en Wh, separee en heures pleines et creuses.
struct EnergyBucket: Identifiable, Equatable, Codable {
    let room: String
    let start: Date
    let end: Date
    /// Heures pleines (`sum_energy_elec$1`).
    let peakWh: Double
    /// Heures creuses (`sum_energy_elec$2`).
    let offPeakWh: Double

    var id: String { "\(room)|\(start.timeIntervalSince1970)" }
    var totalWh: Double { peakWh + offPeakWh }

    /// Decode la reponse de `gethomemeasure`. L'horodatage d'une valeur est le MILIEU de sa tranche.
    static func parse(_ response: [String: Any], names: [String: String], scale: EnergyScale) -> [EnergyBucket] {
        let rooms = (((response["body"] as? [String: Any])?["home"] as? [String: Any])?["rooms"] as? [[String: Any]]) ?? []
        var out: [EnergyBucket] = []
        for r in rooms {
            guard let id = r["id"] as? String, let name = names[id] else { continue }
            for block in (r["measures"] as? [[String: Any]]) ?? [] {
                guard let beg = (block["beg_time"] as? NSNumber)?.doubleValue,
                      let rows = block["value"] as? [[Any]] else { continue }
                let step = (block["step_time"] as? NSNumber)?.doubleValue ?? scale.step
                for (i, row) in rows.enumerated() {
                    // null = pas de mesure sur la tranche
                    let peak = row.indices.contains(0) ? (row[0] as? NSNumber)?.doubleValue ?? 0 : 0
                    let off = row.indices.contains(1) ? (row[1] as? NSNumber)?.doubleValue ?? 0 : 0
                    let start = Date(timeIntervalSince1970: beg + Double(i) * step - step / 2)
                    out.append(EnergyBucket(room: name, start: start, end: start.addingTimeInterval(step),
                                            peakWh: peak, offPeakWh: off))
                }
            }
        }
        return out.sorted { ($0.start, $0.room) < ($1.start, $1.room) }
    }
}
