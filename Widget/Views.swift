import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Entree

struct IntuisEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    let tab: String
    let error: String?
}

// MARK: - Vue principale

struct IntuisWidgetView: View {
    let entry: IntuisEntry

    var body: some View {
        VStack(spacing: 8) {
            TopBar(entry: entry)
            if let snap = entry.snapshot {
                if entry.tab == "planning" {
                    PlanningView(snap: snap)
                } else {
                    NowView(snap: snap)
                }
            } else {
                Spacer()
                Text(entry.error ?? "Chargement…")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Spacer()
            }
            if let e = entry.error, entry.snapshot != nil {
                Text(e).font(.system(size: 9)).foregroundStyle(.orange).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Barre du haut : Actuellement | Planning

struct TopBar: View {
    let entry: IntuisEntry

    var body: some View {
        HStack(spacing: 6) {
            tabButton("Actuellement", tab: "now")
            tabButton("Planning", tab: "planning")
            Spacer(minLength: 4)
            if let o = entry.snapshot?.outdoorTemp {
                Label(fmt(o), systemImage: "thermometer.sun")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            Button(intent: RefreshIntent()) {
                Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary).frame(width: 22, height: 22)
            }.buttonStyle(.plain)
        }
    }

    private func tabButton(_ title: String, tab: String) -> some View {
        let active = entry.tab == tab
        return Button(intent: SelectTabIntent(tab: tab)) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(active ? Color.white.opacity(0.95) : Color.white.opacity(0.10)))
                .foregroundStyle(active ? Color.black : Color.white.opacity(0.75))
        }.buttonStyle(.plain)
    }
}

// MARK: - Onglet "Actuellement" : un curseur vertical par piece

struct NowView: View {
    let snap: Snapshot

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(snap.rooms) { room in
                RoomColumn(room: room)
            }
        }
    }
}

struct RoomColumn: View {
    let room: Room

    var body: some View {
        VStack(spacing: 4) {
            Text(room.name)
                .font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 3) {
                Text(fmt(room.measured)).font(.system(size: 26, weight: .bold, design: .rounded))
                if room.isHeating { Image(systemName: "flame.fill").font(.system(size: 11)).foregroundStyle(.orange) }
                if room.openWindow { Image(systemName: "window.vertical.open").font(.system(size: 11)).foregroundStyle(.cyan) }
            }
            .minimumScaleFactor(0.7).lineLimit(1)

            stepButton("plus", delta: 0.5)
            TempBar(room: room)
            stepButton("minus", delta: -0.5)

            Text("Consigne \(fmt(room.setpoint))")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.color(for: room.setpoint ?? 19))
            Text(room.mode == "home" ? "Planning" : (room.mode == "manual" ? "Manuel" : room.mode))
                .font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(_ symbol: String, delta: Double) -> some View {
        Button(intent: AdjustTempIntent(roomId: room.id, delta: delta)) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                .frame(maxWidth: .infinity).frame(height: 18)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.10)))
        }.buttonStyle(.plain)
    }
}

/// Curseur vertical : chaque segment est un bouton qui fixe la consigne.
/// Haut = chaud (rouge/orange), bas = froid (bleu). Le trait blanc = temperature mesuree.
struct TempBar: View {
    let room: Room
    private let temps: [Double] = Array(stride(from: 26.0, through: 7.0, by: -1.0)) // du haut vers le bas

    var body: some View {
        let setpoint = room.setpoint ?? 7
        let measuredSeg = room.measured.map { floor($0) }
        VStack(spacing: 2) {
            ForEach(temps, id: \.self) { t in
                Button(intent: SetTempIntent(roomId: room.id, temp: t)) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.color(for: t).opacity(t <= setpoint + 0.01 ? 1 : 0.16))
                        if measuredSeg == t {
                            Capsule().fill(.white).frame(height: 2.5).padding(.horizontal, 2)
                                .shadow(color: .black.opacity(0.5), radius: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Onglet "Planning" : modes, zones, retour au planning par piece

struct PlanningView: View {
    let snap: Snapshot

    var body: some View {
        VStack(spacing: 10) {
            // Modes globaux
            HStack(spacing: 6) {
                modeButton("Planning", "schedule", "calendar")
                modeButton("Absent", "away", "figure.walk.departure")
                modeButton("Hors-gel", "hg", "snowflake")
            }
            // Zone en cours
            HStack {
                Text("Zone en cours").font(.system(size: 10)).foregroundStyle(.secondary)
                Text(snap.currentZone()?.name ?? "–").font(.system(size: 11, weight: .semibold))
                Spacer()
            }
            // Zones applicables d'un clic
            VStack(alignment: .leading, spacing: 4) {
                Text("Appliquer une zone à toutes les pièces").font(.system(size: 10)).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(snap.zones) { z in
                        Button(intent: ApplyZoneIntent(zoneId: z.id)) {
                            VStack(spacing: 1) {
                                Text(z.name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                let avg = z.temps.values.isEmpty ? nil : z.temps.values.reduce(0, +) / Double(z.temps.count)
                                Text(fmt(avg)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.8))
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8)
                                .fill(Theme.color(for: z.temps.values.max() ?? 19).opacity(0.28)))
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .stroke(Theme.color(for: z.temps.values.max() ?? 19).opacity(0.6), lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
            // Pieces
            VStack(spacing: 5) {
                ForEach(snap.rooms) { room in
                    HStack {
                        Text(room.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Spacer()
                        Text(fmt(room.setpoint)).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.color(for: room.setpoint ?? 19))
                        if room.mode == "home" {
                            Text("Planning").font(.system(size: 10)).foregroundStyle(.secondary)
                                .frame(width: 62)
                        } else {
                            Button(intent: RoomToScheduleIntent(roomId: room.id)) {
                                Label("Planning", systemImage: "arrow.uturn.backward")
                                    .font(.system(size: 10, weight: .semibold))
                                    .frame(width: 62).padding(.vertical, 3)
                                    .background(Capsule().fill(Color.white.opacity(0.14)))
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                }
            }
        }
    }

    private func modeButton(_ title: String, _ mode: String, _ icon: String) -> some View {
        let active = snap.thermMode == mode
        return Button(intent: SetModeIntent(mode: mode)) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 11))
                Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9)
                .fill(active ? Color.accentColor : Color.white.opacity(0.10)))
            .foregroundStyle(.white)
        }.buttonStyle(.plain)
    }
}
