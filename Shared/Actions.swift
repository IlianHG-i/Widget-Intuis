import Foundation

/// Actions appelees par les boutons du widget : mise a jour optimiste, appel API, rafraichissement.
enum Actions {
    static let minTemp = 7.0
    static let maxTemp = 28.0

    static func clamp(_ t: Double) -> Double { min(max((t * 2).rounded() / 2, minTemp), maxTemp) }

    static func refresh() async {
        do {
            Store.shared.snapshot = try await IntuisClient.shared.fetchSnapshot()
            Store.shared.lastError = nil
        } catch {
            Store.shared.lastError = error.localizedDescription
        }
    }

    private static func run(optimistic: (inout Snapshot) -> Void,
                            call: (Snapshot) async throws -> Void) async {
        guard var snap = Store.shared.snapshot else { await refresh(); return }
        let before = snap
        optimistic(&snap)
        Store.shared.snapshot = snap
        do {
            try await call(before)
            try? await Task.sleep(nanoseconds: 900_000_000)
            await refresh()
        } catch {
            Store.shared.snapshot = before
            Store.shared.lastError = error.localizedDescription
        }
    }

    static func setTemp(roomId: String, temp: Double) async {
        await setTemps([roomId: clamp(temp)])
    }

    static func adjust(roomId: String, delta: Double) async {
        guard let r = Store.shared.snapshot?.rooms.first(where: { $0.id == roomId }) else { return }
        await setTemps([roomId: clamp((r.setpoint ?? r.measured ?? 19) + delta)])
    }

    static func setTemps(_ temps: [String: Double]) async {
        await run(optimistic: { s in
            for i in s.rooms.indices { if let t = temps[s.rooms[i].id] { s.rooms[i].setpoint = t; s.rooms[i].mode = "manual" } }
        }, call: { s in
            try await IntuisClient.shared.setRoomTemps(homeId: s.homeId, temps: temps, durationMinutes: s.defaultDuration)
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
}
