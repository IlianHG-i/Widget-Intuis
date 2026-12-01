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

    func currentZone(at date: Date = Date()) -> Zone? {
        let entries = timetable.sorted { $0.offset < $1.offset }
        guard !entries.isEmpty else { return nil }
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: timezone) ?? .current
        let c = cal.dateComponents([.weekday, .hour, .minute], from: date)
        // Calendar iso8601 : 1 = lundi
        let weekMinute = ((c.weekday ?? 1) - 1) * 1440 + (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let entry = entries.last(where: { $0.offset <= weekMinute }) ?? entries.last!
        return zones.first { $0.id == entry.zoneId }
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
