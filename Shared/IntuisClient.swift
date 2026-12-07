import Foundation

enum IntuisError: LocalizedError {
    case http(Int, String)
    case badResponse(String)
    case noHome

    var errorDescription: String? {
        switch self {
        case .http(let code, let body): return "Erreur \(code) : \(body.prefix(160))"
        case .badResponse(let m): return "Réponse inattendue : \(m)"
        case .noHome: return "Aucune maison trouvée"
        }
    }
}

actor IntuisClient {
    static let shared = IntuisClient()

    private struct Token: Codable {
        var access: String
        var refresh: String?
        var expires: Date
    }

    private var base: URL { URL(string: Config.baseURL)! }

    // MARK: Auth

    private func loadToken() -> Token? {
        guard let data = Store.shared.tokenData else { return nil }
        return try? JSONDecoder().decode(Token.self, from: data)
    }

    private func saveToken(_ t: Token?) {
        Store.shared.tokenData = t.flatMap { try? JSONEncoder().encode($0) }
    }

    private func requestToken(_ form: [String: String]) async throws -> Token {
        var req = URLRequest(url: base.appendingPathComponent("oauth2/token"))
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Self.encode(form)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw IntuisError.http(status, String(decoding: data, as: UTF8.self)) }
        guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = j["access_token"] as? String else {
            throw IntuisError.badResponse("token")
        }
        let exp = (j["expires_in"] as? Double) ?? 10800
        return Token(access: access, refresh: j["refresh_token"] as? String,
                     expires: Date().addingTimeInterval(exp))
    }

    private func validToken(forceNew: Bool = false) async throws -> String {
        if !forceNew, let t = loadToken(), t.expires > Date().addingTimeInterval(60) { return t.access }
        if let r = loadToken()?.refresh {
            let form = ["grant_type": "refresh_token", "refresh_token": r,
                        "client_id": Config.clientId, "client_secret": Config.clientSecret]
            if let t = try? await requestToken(form) { saveToken(t); return t.access }
        }
        let t = try await requestToken([
            "grant_type": "password", "client_id": Config.clientId, "client_secret": Config.clientSecret,
            "username": Config.username, "password": Config.password, "scope": Config.scope,
            "user_prefix": "muller",
        ])
        saveToken(t)
        return t.access
    }

    // MARK: HTTP

    private static func encode(_ form: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let s = form.map { k, v in
            "\(k.addingPercentEncoding(withAllowedCharacters: allowed)!)=\(v.addingPercentEncoding(withAllowedCharacters: allowed)!)"
        }.joined(separator: "&")
        return Data(s.utf8)
    }

    private func send(path: String, form: [String: String]? = nil, json: [String: Any]? = nil,
                      retry: Bool = true) async throws -> [String: Any] {
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("Bearer \(try await validToken())", forHTTPHeaderField: "Authorization")
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        } else {
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = Self.encode(form ?? [:])
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if (status == 401 || status == 403) && retry {
            saveToken(nil)
            _ = try await validToken(forceNew: true)
            return try await send(path: path, form: form, json: json, retry: false)
        }
        guard (200..<300).contains(status) else {
            throw IntuisError.http(status, String(decoding: data, as: UTF8.self))
        }
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    // MARK: Lecture

    func fetchSnapshot() async throws -> Snapshot {
        let data = try await send(path: "api/homesdata", form: [:])
        guard let homes = (data["body"] as? [String: Any])?["homes"] as? [[String: Any]],
              let home = homes.first else { throw IntuisError.noHome }
        let homeId = home["id"] as! String

        let st = try await send(path: "api/homestatus", form: ["home_id": homeId])
        let sHome = ((st["body"] as? [String: Any])?["home"] as? [String: Any]) ?? [:]
        let sRooms = (sHome["rooms"] as? [[String: Any]]) ?? []
        let sModules = (sHome["modules"] as? [[String: Any]]) ?? []

        let rooms: [Room] = ((home["rooms"] as? [[String: Any]]) ?? []).compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            let s = sRooms.first { ($0["id"] as? String) == id } ?? [:]
            let end = (s["therm_setpoint_end_time"] as? Double).map { Date(timeIntervalSince1970: $0) }
            return Room(id: id, name: (r["name"] as? String) ?? id,
                        measured: s["therm_measured_temperature"] as? Double,
                        setpoint: s["therm_setpoint_temperature"] as? Double,
                        mode: (s["therm_setpoint_mode"] as? String) ?? "home",
                        endTime: end, openWindow: (s["open_window"] as? Bool) ?? false,
                        presence: s["presence"] as? Bool, anticipating: s["anticipating"] as? Bool)
        }

        let schedules = (home["therm_schedules"] as? [[String: Any]]) ?? []
        let sched = schedules.first { ($0["selected"] as? Bool) == true } ?? schedules.first
        let zones: [Zone] = ((sched?["zones"] as? [[String: Any]]) ?? []).compactMap { z in
            guard let id = z["id"] as? Int else { return nil }
            var temps: [String: Double] = [:]
            for rt in (z["rooms_temp"] as? [[String: Any]]) ?? [] {
                if let rid = rt["room_id"] as? String, let t = rt["temp"] as? Double { temps[rid] = t }
                else if let rid = rt["room_id"] as? String, let t = rt["temp"] as? Int { temps[rid] = Double(t) }
            }
            return Zone(id: id, name: (z["name"] as? String) ?? "Zone \(id)", temps: temps)
        }
        let timetable: [TimetableEntry] = ((sched?["timetable"] as? [[String: Any]]) ?? []).compactMap {
            guard let z = $0["zone_id"] as? Int, let o = $0["m_offset"] as? Int else { return nil }
            return TimetableEntry(zoneId: z, offset: o)
        }
        let outdoor = sModules.compactMap { $0["outdoor_temperature"] as? Double }.first

        return Snapshot(
            homeId: homeId, homeName: (home["name"] as? String) ?? "Maison",
            timezone: (home["timezone"] as? String) ?? "Europe/Paris",
            thermMode: (home["therm_mode"] as? String) ?? "schedule",
            rooms: rooms, zones: zones, timetable: timetable, outdoorTemp: outdoor,
            defaultDuration: (home["therm_setpoint_default_duration"] as? Int) ?? 180,
            fetchedAt: Date(),
            wifi: sModules.compactMap { $0["wifi_strength"] as? Int }.first)
    }

    // MARK: Consommation (Wh par piece, heures pleines et creuses)

    /// Consommation electrique des radiateurs depuis `since` (aligne sur une frontiere de tranche par l'appelant).
    func fetchEnergy(since: Date, scale: EnergyScale) async throws -> [EnergyBucket] {
        let data = try await send(path: "api/homesdata", form: [:])
        guard let home = ((data["body"] as? [String: Any])?["homes"] as? [[String: Any]])?.first,
              let homeId = home["id"] as? String else { throw IntuisError.noHome }
        var names: [String: String] = [:]
        let items: [[String: Any]] = ((home["rooms"] as? [[String: Any]]) ?? []).compactMap { r in
            guard let id = r["id"] as? String, let bridge = r["therm_relay"] as? String else { return nil }
            names[id] = (r["name"] as? String) ?? id
            return ["id": id, "bridge": bridge, "type": ["sum_energy_elec$1", "sum_energy_elec$2"]]
        }
        guard !items.isEmpty else { return [] }
        let payload: [String: Any] = [
            "home": ["id": homeId, "rooms": items],
            "scale": scale.rawValue,
            "date_begin": Int(since.timeIntervalSince1970),
            "date_end": Int(Date().timeIntervalSince1970),
        ]
        let r = try await send(path: "api/gethomemeasure", json: payload)
        return EnergyBucket.parse(r, names: names, scale: scale)
    }

    // MARK: Ecriture (endpoint setstate, JSON)

    private func setState(homeId: String, _ payload: [String: Any]) async throws {
        var home = payload
        home["id"] = homeId
        let r = try await send(path: "api/setstate", json: ["home": home])
        if let status = r["status"] as? String, status != "ok" {
            throw IntuisError.badResponse("setstate: \(status)")
        }
    }

    /// Consignes manuelles pour une ou plusieurs pieces.
    func setRoomTemps(homeId: String, temps: [String: Double], durationMinutes: Int) async throws {
        try await setRoomTemps(homeId: homeId, temps: temps, until: Date().addingTimeInterval(Double(durationMinutes) * 60))
    }

    /// Consignes manuelles qui se terminent a l'heure donnee.
    func setRoomTemps(homeId: String, temps: [String: Double], until: Date) async throws {
        let end = Int(until.timeIntervalSince1970)
        let rooms: [[String: Any]] = temps.map { id, t in
            ["id": id, "therm_setpoint_mode": "manual",
             "therm_setpoint_temperature": t, "therm_setpoint_end_time": end]
        }
        try await setState(homeId: homeId, ["rooms": rooms])
    }

    /// Une piece repart sur le planning.
    func roomBackToSchedule(homeId: String, roomId: String) async throws {
        try await setState(homeId: homeId, ["rooms": [["id": roomId, "therm_setpoint_mode": "home"]]])
    }

    /// Plusieurs pieces repartent sur le planning.
    func roomsBackToSchedule(homeId: String, roomIds: [String]) async throws {
        guard !roomIds.isEmpty else { return }
        try await setState(homeId: homeId, ["rooms": roomIds.map { ["id": $0, "therm_setpoint_mode": "home"] }])
    }

    /// Mode global : "schedule", "away", "hg" (endpoint dedie : setstate refuse ce champ sans "rooms").
    func setThermMode(homeId: String, mode: String) async throws {
        let r = try await send(path: "api/setthermmode", form: ["home_id": homeId, "mode": mode])
        if let status = r["status"] as? String, status != "ok" {
            throw IntuisError.badResponse("setthermmode: \(status)")
        }
    }

    /// Remplace la timetable du planning chauffage selectionne (le reste du planning est renvoye tel quel).
    func syncTimetable(homeId: String, timetable: [TimetableEntry]) async throws {
        let data = try await send(path: "api/homesdata", form: [:])
        guard let home = ((data["body"] as? [String: Any])?["homes"] as? [[String: Any]])?.first(where: { ($0["id"] as? String) == homeId }),
              let schedules = home["therm_schedules"] as? [[String: Any]],
              let sched = schedules.first(where: { ($0["selected"] as? Bool) == true }) ?? schedules.first,
              let scheduleId = sched["id"] as? String else { throw IntuisError.badResponse("planning introuvable") }
        let payload: [String: Any] = [
            "home_id": homeId, "schedule_id": scheduleId, "name": sched["name"] ?? "Planning",
            "hg_temp": sched["hg_temp"] ?? 7, "away_temp": sched["away_temp"] ?? 12,
            "timetable": timetable.sorted { $0.offset < $1.offset }.map { ["zone_id": $0.zoneId, "m_offset": $0.offset] },
            "zones": sched["zones"] ?? [], "schedule_type": "therm",
        ]
        let r = try await send(path: "api/synchomeschedule", json: payload)
        // Le serveur peut repondre 200 avec une erreur dans le corps.
        if let err = (r["body"] as? [String: Any])?["error"] as? [String: Any] {
            throw IntuisError.badResponse((err["message"] as? String) ?? "synchomeschedule refuse")
        }
        // Verification : on relit le planning et on compare a ce qu'on voulait ecrire.
        try? await Task.sleep(nanoseconds: 700_000_000)
        let check = try await send(path: "api/homesdata", form: [:])
        if let h = ((check["body"] as? [String: Any])?["homes"] as? [[String: Any]])?.first(where: { ($0["id"] as? String) == homeId }),
           let ss = h["therm_schedules"] as? [[String: Any]],
           let sel = ss.first(where: { ($0["id"] as? String) == scheduleId }),
           let tt = sel["timetable"] as? [[String: Any]] {
            let got = Set(tt.compactMap { e -> String? in
                guard let z = e["zone_id"] as? Int, let o = e["m_offset"] as? Int else { return nil }; return "\(o):\(z)" })
            let want = Set(timetable.map { "\($0.offset):\($0.zoneId)" })
            if got != want { throw IntuisError.badResponse("le planning relu ne correspond pas a la demande") }
        }
    }
}
