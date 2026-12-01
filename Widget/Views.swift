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

// MARK: - Vue principale (taille moyenne)

struct IntuisWidgetView: View {
    let entry: IntuisEntry

    var body: some View {
        VStack(spacing: 6) {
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
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(3)
                Spacer()
            }
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Barre du haut : Actuellement | Planning

struct TopBar: View {
    let entry: IntuisEntry

    var body: some View {
        HStack(spacing: 5) {
            tabButton("Actuellement", tab: "now")
            tabButton("Planning", tab: "planning")
            Spacer(minLength: 2)
            if let e = entry.error, entry.snapshot != nil {
                Text(e).font(.system(size: 8)).foregroundStyle(.orange).lineLimit(1).frame(maxWidth: 80)
            } else if entry.tab == "planning", let z = entry.snapshot?.currentZone() {
                Text(z.name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            } else if let o = entry.snapshot?.outdoorTemp {
                Label(fmt(o), systemImage: "thermometer.sun")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
            Button(intent: RefreshIntent()) {
                Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary).frame(width: 18, height: 18)
            }.buttonStyle(.plain)
        }
        .frame(height: 22)
    }

    private func tabButton(_ title: String, tab: String) -> some View {
        let active = entry.tab == tab
        return Button(intent: SelectTabIntent(tab: tab)) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(active ? Color.white.opacity(0.95) : Color.white.opacity(0.10)))
                .foregroundStyle(active ? Color.black : Color.white.opacity(0.75))
        }.buttonStyle(.plain)
    }
}

// MARK: - Onglet "Actuellement" : un curseur vertical par piece

struct NowView: View {
    let snap: Snapshot

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(snap.rooms) { room in
                RoomColumn(room: room)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct RoomColumn: View {
    let room: Room

    var body: some View {
        HStack(alignment: .top, spacing: 5) {
            TempBar(room: room).frame(width: 17)
            VStack(alignment: .leading, spacing: 1) {
                Text(room.name)
                    .font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(.white.opacity(0.85))
                HStack(spacing: 2) {
                    Text(fmt(room.measured)).font(.system(size: 21, weight: .bold, design: .rounded))
                    if room.isHeating { Image(systemName: "flame.fill").font(.system(size: 9)).foregroundStyle(.orange) }
                    if room.openWindow { Image(systemName: "window.vertical.open").font(.system(size: 9)).foregroundStyle(.cyan) }
                }
                .minimumScaleFactor(0.6).lineLimit(1)
                Text("→ \(fmt(room.setpoint))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.color(for: room.setpoint ?? 19))
                Text(room.mode == "home" ? "Planning" : (room.mode == "manual" ? "Manuel" : room.mode))
                    .font(.system(size: 8)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    stepButton("minus", delta: -0.5)
                    stepButton("plus", delta: 0.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func stepButton(_ symbol: String, delta: Double) -> some View {
        Button(intent: AdjustTempIntent(roomId: room.id, delta: delta)) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold))
                .frame(maxWidth: .infinity).frame(height: 17)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.12)))
        }.buttonStyle(.plain)
    }
}

/// Curseur vertical : chaque segment est un bouton qui fixe la consigne.
/// Haut = chaud (rouge/orange), bas = froid (bleu). Le trait blanc = temperature mesuree.
struct TempBar: View {
    let room: Room
    private let temps: [Double] = Array(stride(from: 25.0, through: 10.0, by: -1.0)) // haut -> bas

    var body: some View {
        let setpoint = room.setpoint ?? 7
        let measuredSeg = room.measured.map { floor($0) }
        VStack(spacing: 1.5) {
            ForEach(temps, id: \.self) { t in
                Button(intent: SetTempIntent(roomId: room.id, temp: t)) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.color(for: t).opacity(t <= setpoint + 0.01 ? 1 : 0.16))
                        if measuredSeg == t {
                            Capsule().fill(.white).frame(height: 2).padding(.horizontal, 1)
                                .shadow(color: .black.opacity(0.5), radius: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Onglet "Planning" : modes globaux + zones

struct PlanningView: View {
    let snap: Snapshot

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                modeButton("Planning", "schedule", "calendar")
                modeButton("Absent", "away", "figure.walk.departure")
                modeButton("Hors-gel", "hg", "snowflake")
            }
            .frame(height: 30)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                ForEach(snap.zones) { z in
                    let hot = z.temps.values.max() ?? 19
                    Button(intent: ApplyZoneIntent(zoneId: z.id)) {
                        HStack(spacing: 4) {
                            Text(z.name).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            Text(fmt(z.temps.values.isEmpty ? nil : z.temps.values.reduce(0, +) / Double(z.temps.count)))
                                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(.horizontal, 7)
                        .frame(maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.color(for: hot).opacity(0.28)))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.color(for: hot).opacity(0.6), lineWidth: 1))
                    }.buttonStyle(.plain)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func modeButton(_ title: String, _ mode: String, _ icon: String) -> some View {
        let active = snap.thermMode == mode
        return Button(intent: SetModeIntent(mode: mode)) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10))
                Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8)
                .fill(active ? Color.accentColor : Color.white.opacity(0.10)))
            .foregroundStyle(.white)
        }.buttonStyle(.plain)
    }
}
