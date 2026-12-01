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
                Text(e).font(.system(size: 8)).foregroundStyle(.orange).lineLimit(1).frame(maxWidth: 55)
            } else if entry.tab == "planning", let z = entry.snapshot?.currentZone() {
                Text(z.name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            } else if let o = entry.snapshot?.outdoorTemp {
                Label(fmt(o), systemImage: "thermometer.sun")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
            resetButton
            Button(intent: RefreshIntent()) {
                Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary).frame(width: 18, height: 18)
            }.buttonStyle(.plain)
        }
        .frame(height: 22)
    }

    /// Reset : supprime les valeurs mises a la main, retour aux valeurs du planning.
    private var resetButton: some View {
        let dirty = entry.snapshot.map { $0.thermMode != "schedule" || $0.rooms.contains { $0.mode != "home" } } ?? false
        return Button(intent: ResetIntent()) {
            Label("Reset", systemImage: "arrow.uturn.backward")
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(dirty ? 0.20 : 0.07)))
                .foregroundStyle(Color.white.opacity(dirty ? 0.95 : 0.4))
        }.buttonStyle(.plain)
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
        HStack(alignment: .top, spacing: 6) {
            GlassSlider(room: room).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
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
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.color(for: room.setpoint ?? 19))
                Text(room.mode == "home" ? "Planning" : (room.mode == "manual" ? "Manuel" : room.mode))
                    .font(.system(size: 9)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Curseur vertical "verre clair". WidgetKit n'accepte que des clics (pas de glisser) :
/// un clic n'importe ou sur la piste place la bille a cet endroit, arrondi au 0,5 deg.
/// La bille reste a la consigne. Le petit trait blanc a droite = temperature mesuree.
struct GlassSlider: View {
    let room: Room

    static let minT = 10.0, maxT = 25.0, step = 0.5
    private let knobW: CGFloat = 24, knobH: CGFloat = 12, trackW: CGFloat = 12
    private let r: CGFloat = 2.5   // coins quasi droits : forme rectangulaire
    private let values: [Double] = Array(stride(from: 25.0, through: 10.0, by: -0.5)) // haut -> bas
    private let gradient = Gradient(colors: stride(from: 10.0, through: 25.0, by: 1.0).map { Theme.color(for: $0) })

    var body: some View {
        GeometryReader { geo in
            let H = geo.size.height
            let L = max(H - knobH, 1)
            let n = Double(values.count)
            let y: (Double) -> CGFloat = { t in
                let c = min(max(t, Self.minT), Self.maxT)
                return knobH / 2 + CGFloat((Self.maxT - c) / Self.step + 0.5) * L / CGFloat(n)
            }
            let knobY = y(room.setpoint ?? Self.minT)

            ZStack(alignment: .topLeading) {
                // Piste en verre
                RoundedRectangle(cornerRadius: r).fill(Color.white.opacity(0.025))
                    .overlay(RoundedRectangle(cornerRadius: r).stroke(
                        LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.04), .white.opacity(0.18)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                    .frame(width: trackW, height: H)
                    .position(x: 13, y: H / 2)

                // Partie remplie : degrade bleu (froid) -> rouge (chaud), jusqu'a la poignee
                RoundedRectangle(cornerRadius: r - 1)
                    .fill(LinearGradient(gradient: gradient, startPoint: .bottom, endPoint: .top))
                    .frame(width: trackW - 3, height: H - 3)
                    .mask(alignment: .bottom) { Rectangle().frame(height: max(H - knobY, 0)) }
                    .saturation(1.15)
                    .opacity(0.88)
                    .overlay(alignment: .leading) {
                        // reflet de verre sur le bord gauche
                        Rectangle().fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 2.5).mask(alignment: .bottom) { Rectangle().frame(height: max(H - knobY, 0)) }
                    }
                    .position(x: 13, y: H / 2)

                // Temperature mesuree
                if let m = room.measured {
                    Rectangle().fill(.white).frame(width: 7, height: 2)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .position(x: 13 + trackW / 2 + 3, y: y(m))
                }

                // Poignee de verre rectangulaire, avec stries
                RoundedRectangle(cornerRadius: r)
                    .fill(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: r).stroke(
                        LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.15)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                    .overlay(VStack(spacing: 1.5) {
                        ForEach(0..<3, id: \.self) { _ in
                            Rectangle().fill(Theme.color(for: room.setpoint ?? Self.minT).opacity(0.8)).frame(width: 12, height: 1)
                        }
                    })
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                    .frame(width: knobW, height: knobH)
                    .position(x: 13, y: knobY)

                // Zones cliquables invisibles : une par demi-degre
                VStack(spacing: 0) {
                    ForEach(values, id: \.self) { t in
                        Button(intent: SetTempIntent(roomId: room.id, temp: t)) {
                            Color.clear.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(height: L / CGFloat(n))
                    }
                }
                .padding(.vertical, knobH / 2)
                .frame(width: 26)
            }
        }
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
