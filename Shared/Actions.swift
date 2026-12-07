import Foundation
import WidgetKit

/// Actions appelees par les boutons du widget : mise a jour optimiste, appel API, rafraichissement.
enum Actions {
    static let minTemp = 7.0
    static let maxTemp = 28.0

    static func clamp(_ t: Double) -> Double { min(max((t * 2).rounded() / 2, minTemp), maxTemp) }

    static func refresh() async {
        do {
            let snap = try await IntuisClient.shared.fetchSnapshot()
            Store.shared.snapshot = snap
            Store.shared.lastError = nil
            #if APP_TARGET
            StatsLog.record(snap)   // l'historique n'est tenu que par l'app (le widget a son propre conteneur)
            #endif
        } catch {
            Store.shared.lastError = error.localizedDescription
        }
        await applyArmedEvening()
        await refreshEnergy()
    }

    /// Bouton « Soir » arme : des 20h, les pieces passent a 18 °C jusqu'a 22h. Appele a chaque relecture
    /// (l'app relit toutes les 30 s), donc le declenchement a lieu dans la minute qui suit 20h.
    static func applyArmedEvening() async {
        let now = Date()
        guard Evening.isArmed(now: now), let start = Evening.start(on: now), now >= start,
              let snap = Store.shared.snapshot, let end = Evening.end(after: now) else { return }
        Store.shared.eveningArmedDay = nil
        if !Evening.isOn(snap, now: now) { await turnOnEvening(snap, until: end) }
    }

    /// Consommation des 7 derniers jours, par heure (aujourd'hui et hier pour l'affichage, le reste pour estimer la
    /// puissance de chaque radiateur). Au plus une lecture toutes les 4 min ; une erreur garde l'ancien cache.
    static func refreshEnergy() async {
        if let c = Store.shared.energyCache, Date().timeIntervalSince(c.fetchedAt) < 240 { return }
        let since = Calendar.current.startOfDay(for: Date().addingTimeInterval(-6 * 86_400))
        if let buckets = try? await IntuisClient.shared.fetchEnergy(since: since, scale: .hour) {
            Store.shared.energyCache = Store.EnergyCache(fetchedAt: Date(), buckets: buckets)
        }
    }

    /// 1) etat optimiste ecrit + widget recharge tout de suite (affichage instantane)
    /// 2) appel API en arriere-plan  3) en cas d'echec, retour a l'etat precedent
    private static func run(optimistic: (inout Snapshot) -> Void,
                            call: (Snapshot) async throws -> Void) async {
        guard var snap = Store.shared.snapshot else { await refresh(); return }
        let before = snap
        optimistic(&snap)
        Store.shared.snapshot = snap
        Store.shared.pendingUntil = Date().addingTimeInterval(20)
        WidgetCenter.shared.reloadAllTimelines()
        do {
            try await call(before)
            Store.shared.lastError = nil
        } catch {
            Store.shared.snapshot = before
            Store.shared.pendingUntil = .distantPast
            Store.shared.lastError = error.localizedDescription
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func setTemp(roomId: String, temp: Double) async {
        await setTemps([roomId: clamp(temp)])
    }

    static func setTemps(_ temps: [String: Double]) async {
        await run(optimistic: { s in
            for i in s.rooms.indices { if let t = temps[s.rooms[i].id] { s.rooms[i].setpoint = t; s.rooms[i].mode = "manual" } }
        }, call: { s in
            try await IntuisClient.shared.setRoomTemps(homeId: s.homeId, temps: temps, durationMinutes: s.defaultDuration)
        })
    }

    /// Bouton « Soir » : eteint -> avant 20h il s'arme, de 20h a 22h il chauffe a 18 °C tout de suite ;
    /// arme ou allume -> annule (retour au planning).
    static func toggleEvening() async {
        guard let snap = Store.shared.snapshot else { await refresh(); return }
        let now = Date()
        switch Evening.state(snap, now: now) {
        case .on:
            Store.shared.eveningArmedDay = nil
            await turnOffEvening(snap)
        case .armed:
            Store.shared.eveningArmedDay = nil
        case .off:
            guard let end = Evening.end(after: now), let start = Evening.start(on: now) else { return }
            if now < start {
                Store.shared.eveningArmedDay = Evening.dayKey(now)
            } else {
                await turnOnEvening(snap, until: end)
            }
        }
    }

    private static func turnOnEvening(_ snap: Snapshot, until end: Date) async {
        let temps = Dictionary(uniqueKeysWithValues: snap.rooms.map { ($0.id, Evening.temp) })
        Store.shared.eveningOnAt = Date()
        await run(optimistic: { s in
            for i in s.rooms.indices { s.rooms[i].setpoint = Evening.temp; s.rooms[i].mode = "manual"; s.rooms[i].endTime = end }
        }, call: { s in
            try await IntuisClient.shared.setRoomTemps(homeId: s.homeId, temps: temps, until: end)
        })
    }

    private static func turnOffEvening(_ snap: Snapshot) async {
        let zone = snap.currentZone()
        let ids = snap.rooms.map(\.id)
        Store.shared.eveningOnAt = nil
        await run(optimistic: { s in
            for i in s.rooms.indices {
                s.rooms[i].mode = "home"
                if let t = zone?.temps[s.rooms[i].id] { s.rooms[i].setpoint = t }
            }
        }, call: { s in
            try await IntuisClient.shared.roomsBackToSchedule(homeId: s.homeId, roomIds: ids)
        })
    }

    static func applyZone(id: Int) async {
        guard let z = Store.shared.snapshot?.zones.first(where: { $0.id == id }) else { return }
        await setTemps(z.temps)
    }

    static func roomToSchedule(roomId: String) async {
        await run(optimistic: { s in
            for i in s.rooms.indices where s.rooms[i].id == roomId { s.rooms[i].mode = "home" }
        }, call: { s in
            try await IntuisClient.shared.roomBackToSchedule(homeId: s.homeId, roomId: roomId)
        })
    }

    static func setMode(_ mode: String) async {
        let manual = (Store.shared.snapshot?.rooms ?? []).filter { $0.mode == "manual" }.map(\.id)
        await run(optimistic: { s in
            s.thermMode = mode
            if mode == "schedule" { for i in s.rooms.indices where manual.contains(s.rooms[i].id) { s.rooms[i].mode = "home" } }
        }, call: { s in
            try await IntuisClient.shared.setThermMode(homeId: s.homeId, mode: mode)
            if mode == "schedule" { try await IntuisClient.shared.roomsBackToSchedule(homeId: s.homeId, roomIds: manual) }
        })
    }

    /// Reset : enleve toutes les valeurs manuelles, les pieces repartent sur le planning.
    static func resetToPlanning() async {
        guard let snap = Store.shared.snapshot else { return }
        let manual = snap.rooms.filter { $0.mode != "home" }.map(\.id)
        let needMode = snap.thermMode != "schedule"
        guard !manual.isEmpty || needMode else { return }
        let zone = snap.currentZone()
        await run(optimistic: { s in
            s.thermMode = "schedule"
            for i in s.rooms.indices where manual.contains(s.rooms[i].id) {
                s.rooms[i].mode = "home"
                if let t = zone?.temps[s.rooms[i].id] { s.rooms[i].setpoint = t }
            }
        }, call: { s in
            if needMode { try await IntuisClient.shared.setThermMode(homeId: s.homeId, mode: "schedule") }
            try await IntuisClient.shared.roomsBackToSchedule(homeId: s.homeId, roomIds: manual)
        })
    }

    /// Bouton Weekend a 3 etats : 0 normal -> 1 coupe des samedi 17h30 -> 2 coupe des vendredi 17h30 -> retour au planning d'origine.
    static func toggleWeekend() async {
        guard let snap = Store.shared.snapshot, let off = Weekend.offZoneId(snap.zones) else { return }
        let level = Weekend.level(snap.timetable, off: off)
        let newTimetable: [TimetableEntry]
        if level >= 2 {
            let backup = Store.shared.weekendBackup ?? Weekend.fallbackBackup(from: snap.timetable)
            newTimetable = Weekend.restore(snap.timetable, backup: backup)
        } else {
            if level == 0 { Store.shared.weekendBackup = Weekend.backup(of: snap.timetable) }
            newTimetable = Weekend.apply(snap.timetable, off: off, level: level + 1)
        }
        await run(optimistic: { $0.timetable = newTimetable }, call: { s in
            try await IntuisClient.shared.syncTimetable(homeId: s.homeId, timetable: newTimetable)
        })
    }
}
