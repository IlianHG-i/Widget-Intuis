import Foundation

/// Un releve : l'etat d'une piece a un instant donne.
struct Sample: Identifiable {
    var date: Date
    var roomId: String
    var room: String
    var measured: Double?
    var setpoint: Double?
    /// "home" (planning), "manual", "away", "hg", "off"
    var roomMode: String
    var heating: Bool
    var openWindow: Bool
    /// "schedule", "away", "hg"
    var homeMode: String
    /// zone du planning active a ce moment (Nuit, Comfort...)
    var zone: String
    var outdoor: Double?
    /// Presence detectee dans la piece (nil = inconnu / releve ancien)
    var presence: Bool? = nil
    /// Prechauffage anticipe en cours
    var anticipating: Bool? = nil
    /// Force du Wi-Fi de la passerelle
    var wifi: Int? = nil

    var id: String { "\(date.timeIntervalSince1970)-\(roomId)" }
}

/// Historique des releves dans un CSV (une ligne par piece et par releve), pour en faire des graphiques.
/// Fichier : Application Support/Intuis/history.csv (dans le conteneur de l'app).
enum StatsLog {
    static let header = "timestamp,room_id,room,measured,setpoint,room_mode,heating,open_window,home_mode,zone,outdoor,presence,anticipating,wifi"
    /// Ancien en-tete (11 colonnes) : remplace au premier ecrit, les anciennes lignes restent valides.
    private static let oldHeader = "timestamp,room_id,room,measured,setpoint,room_mode,heating,open_window,home_mode,zone,outdoor"

    /// Un releve toutes les 5 minutes au plus, sauf si une consigne ou un mode change.
    static let minInterval: TimeInterval = 300

    private static let queue = DispatchQueue(label: "intuis.statslog")
    private static var lastDate = Date.distantPast
    private static var lastSignature = ""

    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Intuis", isDirectory: true).appendingPathComponent("history.csv")
    }

    private static func makeFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = .current
        return f
    }

    // MARK: Ecriture

    /// Ajoute les pieces du snapshot au CSV (si l'intervalle est ecoule ou si quelque chose a change).
    static func record(_ snap: Snapshot, now: Date = Date()) {
        let sig = signature(snap)
        queue.sync {
            guard sig != lastSignature || now.timeIntervalSince(lastDate) >= minInterval else { return }
            lastSignature = sig
            lastDate = now
            let fmt = makeFormatter()
            let ts = fmt.string(from: now)
            let zone = snap.currentZone(at: now)?.name ?? ""
            var out = ""
            for r in snap.rooms {
                let cols: [String] = [
                    ts, r.id, r.name,
                    num(r.measured), num(r.setpoint), r.mode,
                    r.isHeating ? "1" : "0", r.openWindow ? "1" : "0",
                    snap.thermMode, zone, num(snap.outdoorTemp),
                    flag(r.presence), flag(r.anticipating), snap.wifi.map(String.init) ?? "",
                ]
                out += cols.map(escape).joined(separator: ",") + "\n"
            }
            append(out)
        }
    }

    private static func signature(_ s: Snapshot) -> String {
        s.thermMode + "|" + s.rooms.map { "\($0.id):\($0.setpoint ?? -1):\($0.mode):\($0.isHeating)" }.joined(separator: ",")
    }

    private static func append(_ text: String) {
        let url = fileURL
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: url.path) {
                try (header + "\n" + text).write(to: url, atomically: true, encoding: .utf8)
                return
            }
            migrateHeader()
            let h = try FileHandle(forWritingTo: url)
            defer { try? h.close() }
            try h.seekToEnd()
            try h.write(contentsOf: Data(text.utf8))
        } catch {
            NSLog("StatsLog: \(error.localizedDescription)")
        }
    }

    private static func num(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "" }
    private static func flag(_ v: Bool?) -> String { v.map { $0 ? "1" : "0" } ?? "" }

    /// Passe l'en-tete a 14 colonnes si le fichier existe avec l'ancien (une seule fois).
    private static func migrateHeader() {
        guard var text = try? String(contentsOf: fileURL, encoding: .utf8), text.hasPrefix(oldHeader + "\n") else { return }
        text.replaceSubrange(text.startIndex..<text.index(text.startIndex, offsetBy: oldHeader.count), with: header)
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    private static func escape(_ s: String) -> String {
        guard s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return s }
        return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Lecture

    /// Releves depuis `since`, tries par date.
    static func load(since: Date) -> [Sample] {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        return samples(fromCSV: text, since: since)
    }

    /// Releves d'un texte CSV (fichier local ou reponse du serveur), depuis `since`, tries par date.
    static func samples(fromCSV text: String, since: Date) -> [Sample] {
        let fmt = makeFormatter()
        var out: [Sample] = []
        for line in text.split(whereSeparator: \.isNewline).dropFirst() {
            let c = parse(String(line))
            guard c.count >= 11, let d = fmt.date(from: c[0]), d >= since else { continue }
            out.append(Sample(date: d, roomId: c[1], room: c[2],
                              measured: Double(c[3]), setpoint: Double(c[4]), roomMode: c[5],
                              heating: c[6] == "1", openWindow: c[7] == "1",
                              homeMode: c[8], zone: c[9], outdoor: Double(c[10]),
                              presence: c.count > 11 ? bool(c[11]) : nil,
                              anticipating: c.count > 12 ? bool(c[12]) : nil,
                              wifi: c.count > 13 ? Int(c[13]) : nil))
        }
        return out.sorted { $0.date < $1.date }
    }

    private static func bool(_ s: String) -> Bool? { s == "1" ? true : (s == "0" ? false : nil) }

    /// Decoupe une ligne CSV (champs entre guillemets acceptes).
    private static func parse(_ line: String) -> [String] {
        var fields: [String] = [], cur = "", quoted = false
        var it = line.makeIterator()
        var pending: Character? = nil
        while let ch = pending ?? it.next() {
            pending = nil
            if quoted {
                if ch == "\"" {
                    if let n = it.next() {
                        if n == "\"" { cur.append("\"") } else { quoted = false; pending = n }
                    } else { quoted = false }
                } else { cur.append(ch) }
            } else if ch == "\"" { quoted = true }
            else if ch == "," { fields.append(cur); cur = "" }
            else { cur.append(ch) }
        }
        fields.append(cur)
        return fields
    }
}
