import Foundation

struct Room: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var measured: Double?
    var setpoint: Double?
    /// "home" = suit le planning, "manual", "away", "hg", "off"
    var mode: String
    var endTime: Date?
    var openWindow: Bool
    /// Presence detectee dans la piece par le radiateur (nil = inconnu)
    var presence: Bool? = nil
    /// Prechauffage anticipe en cours (nil = inconnu)
    var anticipating: Bool? = nil

    var isHeating: Bool {
        guard let m = measured, let s = setpoint else { return false }
        return s > m + 0.2
    }
}

struct Zone: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    /// room_id -> température
    var temps: [String: Double]
}

struct TimetableEntry: Codable, Hashable {
    var zoneId: Int
    /// minutes depuis lundi 00:00
    var offset: Int
}

struct Snapshot: Codable {
    var homeId: String
    var homeName: String
    var timezone: String
    /// "schedule", "away", "hg"
    var thermMode: String
    var rooms: [Room]
    var zones: [Zone]
    var timetable: [TimetableEntry]
    var outdoorTemp: Double?
    var defaultDuration: Int
    var fetchedAt: Date
    /// Force du Wi-Fi de la passerelle (nil = inconnue)
    var wifi: Int? = nil

    /// (jour 0 = lundi ... 6 = dimanche, minute depuis lundi 00:00) dans le fuseau de la maison
    func weekPosition(at date: Date = Date()) -> (day: Int, weekMinute: Int) {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: timezone) ?? .current
        let c = cal.dateComponents([.weekday, .hour, .minute], from: date)
        // `weekday` vaut 1 pour DIMANCHE, meme avec le calendrier iso8601 (verifie : lundi = 2) ; on veut lundi = 0
        let day = ((c.weekday ?? 2) + 5) % 7
        return (day, day * 1440 + (c.hour ?? 0) * 60 + (c.minute ?? 0))
    }

    func currentZone(at date: Date = Date()) -> Zone? {
        let entries = timetable.sorted { $0.offset < $1.offset }
        guard !entries.isEmpty else { return nil }
        let w = weekPosition(at: date).weekMinute
        let entry = entries.last(where: { $0.offset <= w }) ?? entries.last!
        return zones.first { $0.id == entry.zoneId }
    }

    struct DaySegment: Identifiable {
        let id: Int
        let zoneId: Int
        let start: Double   // 0...1 dans la journee
        let end: Double
    }

    /// Plages d'une journee (0 = lundi), avec la zone active a minuit reportee de la veille.
    func daySegments(_ day: Int) -> [DaySegment] {
        let entries = timetable.sorted { $0.offset < $1.offset }
        guard !entries.isEmpty else { return [] }
        let dayStart = day * 1440, dayEnd = dayStart + 1440
        var current = (entries.last(where: { $0.offset <= dayStart }) ?? entries.last!).zoneId
        var cursor = dayStart
        var out: [DaySegment] = []
        for e in entries where e.offset > dayStart && e.offset < dayEnd {
            out.append(DaySegment(id: out.count, zoneId: current, start: Double(cursor - dayStart) / 1440, end: Double(e.offset - dayStart) / 1440))
            current = e.zoneId; cursor = e.offset
        }
        out.append(DaySegment(id: out.count, zoneId: current, start: Double(cursor - dayStart) / 1440, end: 1))
        return out
    }

    /// Rang de chaque zone par temperature moyenne (froid -> chaud), pour lui donner une couleur distincte.
    func zoneRanks() -> [Int: Double] {
        func avg(_ z: Zone) -> Double { z.temps.isEmpty ? 0 : z.temps.values.reduce(0, +) / Double(z.temps.count) }
        let sorted = zones.sorted { (avg($0), $0.id) < (avg($1), $1.id) }
        var out: [Int: Double] = [:]
        for (i, z) in sorted.enumerated() { out[z.id] = sorted.count > 1 ? Double(i) / Double(sorted.count - 1) : 0.5 }
        return out
    }

    static let sample = Snapshot(
        homeId: "demo", homeName: "Maison", timezone: "Europe/Paris", thermMode: "schedule",
        rooms: [
            Room(id: "1", name: "Salle à manger", measured: 18.5, setpoint: 19, mode: "home", endTime: nil, openWindow: false),
            Room(id: "2", name: "Chambre", measured: 17.3, setpoint: 21, mode: "manual", endTime: nil, openWindow: false),
            Room(id: "3", name: "Cuisine", measured: 20.1, setpoint: 16, mode: "home", endTime: nil, openWindow: false),
        ],
        zones: [Zone(id: 0, name: "Comfort", temps: [:]), Zone(id: 1, name: "Nuit", temps: [:])],
        timetable: [], outdoorTemp: 4.2, defaultDuration: 180, fetchedAt: Date())
}
