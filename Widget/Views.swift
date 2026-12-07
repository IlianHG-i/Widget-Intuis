import SwiftUI
import Charts
import WidgetKit
import AppIntents
#if APP_TARGET
import AppKit
#endif

// MARK: - Entree

struct IntuisEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    let tab: String
    let error: String?
    /// Consommation d'hier et d'aujourd'hui (par heure), pour l'onglet ⚡.
    var energy: [EnergyBucket] = []
}

// MARK: - Vue principale (taille moyenne)

struct IntuisWidgetView: View {
    let entry: IntuisEntry
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 6) {
            TopBar(entry: entry)
            if let snap = entry.snapshot {
                if entry.tab == "planning" {
                    PlanningView(snap: snap, now: entry.date)
                } else if entry.tab.hasPrefix("energy") {
                    EnergyView(buckets: entry.energy, now: entry.date, week: entry.tab == "energy-week")
                } else {
                    NowView(snap: snap, energy: entry.energy, now: entry.date)
                }
            } else {
                Spacer()
                Text(entry.error ?? "Chargement…")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(3)
                Spacer()
            }
        }
        .foregroundStyle(Ink(scheme).text)
    }
}

// MARK: - Barre du haut : Actuellement | Planning

struct TopBar: View {
    let entry: IntuisEntry
    @Environment(\.colorScheme) private var scheme
    private var ink: Ink { Ink(scheme) }

    var body: some View {
        // Trois onglets + reset + actualiser : si la place manque, on retire l'info (zone / exterieur) plutot que de tronquer.
        ViewThatFits(in: .horizontal) {
            bar(showInfo: true, eveningLabel: true)
            bar(showInfo: false, eveningLabel: true)
            bar(showInfo: false, eveningLabel: false)
        }
        .frame(height: 22)
    }

    private func bar(showInfo: Bool, eveningLabel: Bool) -> some View {
        HStack(spacing: 5) {
            tabButton("Actuellement", tab: "now")
            tabButton("Planning", tab: "planning")
            tabButton(icon: "bolt.fill", tab: "energy")
            Spacer(minLength: 2)
            if let e = entry.error, entry.snapshot != nil {
                Text(e).font(.system(size: 8)).foregroundStyle(.orange).lineLimit(1).frame(maxWidth: 55)
            } else if showInfo, entry.tab == "planning", let z = entry.snapshot?.currentZone() {
                Text(z.name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            } else if showInfo, !entry.tab.hasPrefix("energy"), let o = entry.snapshot?.outdoorTemp {
                Label(fmt(o), systemImage: "thermometer.sun")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
            eveningButton(label: eveningLabel)
            resetButton
            Button(intent: RefreshIntent()) {
                Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary).frame(width: 18, height: 18)
            }.buttonStyle(.plain)
        }
    }

    /// Reset : supprime les valeurs mises a la main, retour aux valeurs du planning.
    private var resetButton: some View {
        let dirty = entry.snapshot.map { $0.thermMode != "schedule" || $0.rooms.contains { $0.mode != "home" } } ?? false
        return Button(intent: ResetIntent()) {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 7).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 5).fill(ink.tint(dirty ? 0.20 : 0.07)))
                .foregroundStyle(ink.text.opacity(dirty ? 0.95 : 0.4))
        }.buttonStyle(.plain)
    }

    /// « Soir » : Comfort+ (18 °C) de 17h30 a 22h au lieu de 15 °C jusqu'a 20h. Un second clic revient au planning.
    private func eveningButton(label: Bool) -> some View {
        let state = Evening.state(entry.snapshot, now: entry.date)
        let available = state != .off || Evening.end(after: entry.date) != nil
        let orange = Color(red: 1.0, green: 0.54, blue: 0.0)
        return Button(intent: ToggleEveningIntent()) {
            HStack(spacing: 3) {
                Image(systemName: state == .off ? "house" : "house.fill").font(.system(size: 10, weight: .semibold))
                if label { Text(state == .on ? "18°" : state == .armed ? "17h30" : "Soir").font(.system(size: 10, weight: .semibold)) }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(state == .on ? orange : state == .armed ? orange.opacity(0.18) : ink.tint(0.10)))
            .overlay(Capsule().stroke(state == .armed ? orange : Color.clear, lineWidth: 1))
            .foregroundStyle(state == .on ? Color.white : state == .armed ? orange : ink.text.opacity(available ? 0.75 : 0.3))
        }.buttonStyle(.plain)
    }

    private func tabButton(_ title: String? = nil, icon: String? = nil, tab: String) -> some View {
        let active = entry.tab == tab || (tab == "energy" && entry.tab == "energy-week")
        return Button(intent: SelectTabIntent(tab: tab)) {
            Group {
                if let title { Text(title) } else if let icon { Image(systemName: icon) }
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, title == nil ? 8 : 10).padding(.vertical, 4)
            .background(Capsule().fill(active ? ink.text.opacity(0.95) : ink.tint(0.10)))
            .foregroundStyle(active ? ink.onText : ink.text.opacity(0.75))
        }.buttonStyle(.plain)
    }
}

// MARK: - Onglet ⚡ : consommation

/// Consommation electrique (valeurs Intuis) : aujourd'hui, hier, part d'heures creuses et barres heure par heure sur 24 h.
struct EnergyView: View {
    let buckets: [EnergyBucket]
    let now: Date
    /// false : aujourd'hui / hier + 24 h ; true : les 7 derniers jours.
    var week: Bool = false
    @Environment(\.colorScheme) private var scheme

    private static let peak = Color(red: 1.0, green: 0.54, blue: 0.0)
    private static let offPeak = Color(red: 0.30, green: 0.49, blue: 1.0)

    private struct Hour: Identifiable {
        let start: Date
        let peakKWh: Double
        let offPeakKWh: Double
        var id: Date { start }
    }

    private func kwh(_ v: Double) -> String { String(format: v < 10 ? "%.1f" : "%.0f", v) }

    private struct Day: Identifiable {
        let day: Date
        let peakKWh: Double
        let offPeakKWh: Double
        var id: Date { day }
    }

    var body: some View {
        let ink = Ink(scheme)
        let cal = Calendar.current
        let midnight = cal.startOfDay(for: now)
        let weekStart = cal.date(byAdding: .day, value: -6, to: midnight) ?? midnight
        // Ce qui est resume a gauche : aujourd'hui, ou les 7 derniers jours
        let shown = buckets.filter { $0.start >= (week ? weekStart : midnight) }
        let shownKWh = shown.reduce(0) { $0 + $1.totalWh } / 1000
        let yesterdayKWh = buckets.filter { $0.start < midnight && $0.start >= midnight.addingTimeInterval(-86_400) }
            .reduce(0) { $0 + $1.totalWh } / 1000
        let daysWithData = Set(shown.map { cal.startOfDay(for: $0.start) }).count
        let offShare = shownKWh > 0 ? shown.reduce(0) { $0 + $1.offPeakWh } / 1000 / shownKWh : 0
        let caption = week ? "7 derniers jours" : "Aujourd'hui"
        let detail = week ? "Moy. \(kwh(shownKWh / Double(max(daysWithData, 1)))) kWh/j" : "Hier \(kwh(yesterdayKWh)) kWh"

        if buckets.isEmpty {
            VStack { Spacer(); Text("Consommation en cours de chargement…").font(.caption2).foregroundStyle(.secondary); Spacer() }
                .frame(maxWidth: .infinity)
        } else {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    rangePicker(ink)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(kwh(shownKWh)).font(.system(size: 28, weight: .bold, design: .rounded))
                        Text("kWh").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.text.opacity(0.6))
                    }
                    .minimumScaleFactor(0.6).lineLimit(1).padding(.top, 3)
                    Text(caption).font(.system(size: 9, weight: .semibold)).foregroundStyle(ink.text.opacity(0.6))
                    Text(detail).font(.system(size: 10, weight: .medium)).foregroundStyle(ink.text.opacity(0.7))
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Circle().fill(Self.offPeak).frame(width: 6, height: 6)
                        Text("\(Int((offShare * 100).rounded())) % heures creuses").font(.system(size: 9)).foregroundStyle(ink.text.opacity(0.6))
                    }
                }
                .frame(width: 112, alignment: .leading)

                if week {
                    weekChart(from: weekStart, to: midnight.addingTimeInterval(86_400))
                } else {
                    chart(now: now)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    /// Bascule Jour / 7 jours (meme onglet ⚡, deux variantes).
    private func rangePicker(_ ink: Ink) -> some View {
        HStack(spacing: 3) {
            pill("Jour", tab: "energy", active: !week, ink)
            pill("7 jours", tab: "energy-week", active: week, ink)
        }
    }

    private func pill(_ title: String, tab: String, active: Bool, _ ink: Ink) -> some View {
        Button(intent: SelectTabIntent(tab: tab)) {
            Text(title).font(.system(size: 9, weight: .semibold))
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Capsule().fill(active ? ink.text.opacity(0.9) : ink.tint(0.10)))
                .foregroundStyle(active ? ink.onText : ink.text.opacity(0.7))
        }.buttonStyle(.plain)
    }

    /// Une barre par jour sur 7 jours (orange : heures pleines, bleu : heures creuses), toutes pieces confondues.
    private func weekChart(from: Date, to: Date) -> some View {
        let ink = Ink(scheme)
        let cal = Calendar.current
        let byDay = Dictionary(grouping: buckets.filter { $0.start >= from }, by: { cal.startOfDay(for: $0.start) })
        let days = byDay.keys.sorted().map { d in
            Day(day: d, peakKWh: byDay[d]!.reduce(0) { $0 + $1.peakWh } / 1000,
                offPeakKWh: byDay[d]!.reduce(0) { $0 + $1.offPeakWh } / 1000)
        }
        return Chart {
            ForEach(days) { d in
                BarMark(x: .value("Jour", d.day, unit: .day), y: .value("kWh", d.offPeakKWh))
                    .foregroundStyle(Self.offPeak)
                BarMark(x: .value("Jour", d.day, unit: .day), y: .value("kWh", d.peakKWh))
                    .foregroundStyle(Self.peak)
                    .annotation(position: .top, spacing: 1) {
                        Text(kwh(d.peakKWh + d.offPeakKWh)).font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(ink.text.opacity(0.7))
                    }
            }
        }
        .chartXScale(domain: from...to)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true, anchor: .top)
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(ink.text.opacity(0.6))
            }
        }
    }

    /// 24 dernieres heures, une barre par heure (orange : heures pleines, bleu : heures creuses), toutes pieces confondues.
    private func chart(now: Date) -> some View {
        let ink = Ink(scheme)
        let hourStart = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        let from = hourStart.addingTimeInterval(-23 * 3600)
        let byHour = Dictionary(grouping: buckets.filter { $0.start >= from }, by: \.start)
        let hours = byHour.keys.sorted().map { s in
            Hour(start: s, peakKWh: byHour[s]!.reduce(0) { $0 + $1.peakWh } / 1000,
                 offPeakKWh: byHour[s]!.reduce(0) { $0 + $1.offPeakWh } / 1000)
        }
        // Reperes toutes les 6 h pleines (0, 6, 12, 18) plutot que 6 h apres le debut de la fenetre
        let ticks = (0...24).map { from.addingTimeInterval(Double($0) * 3600) }
            .filter { Calendar.current.component(.hour, from: $0) % 6 == 0 && $0 < hourStart.addingTimeInterval(-2 * 3600) }
        return Chart {
            ForEach(hours) { h in
                BarMark(x: .value("Heure", h.start, unit: .hour), y: .value("kWh", h.offPeakKWh))
                    .foregroundStyle(Self.offPeak)
                BarMark(x: .value("Heure", h.start, unit: .hour), y: .value("kWh", h.peakKWh))
                    .foregroundStyle(Self.peak)
            }
        }
        .chartXScale(domain: from...hourStart.addingTimeInterval(3600))
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: ticks) { _ in
                AxisValueLabel(format: .dateTime.hour(), anchor: .top)
                    .font(.system(size: 8)).foregroundStyle(ink.text.opacity(0.55))
            }
        }
    }
}

// MARK: - Onglet "Actuellement" : un curseur vertical par piece

struct NowView: View {
    let snap: Snapshot
    /// Consommation d'hier et d'aujourd'hui : on affiche celle du jour sous chaque radiateur.
    var energy: [EnergyBucket] = []
    var now: Date = Date()

    var body: some View {
        let midnight = Calendar.current.startOfDay(for: now)
        let today = energy.filter { $0.start >= midnight }
        HStack(alignment: .top, spacing: 8) {
            ForEach(snap.rooms) { room in
                // nil tant qu'aucune consommation n'a ete lue (on n'affiche alors rien plutot qu'un faux 0)
                let kwh: Double? = energy.isEmpty ? nil : today.filter { $0.room == room.name }.reduce(0) { $0 + $1.totalWh } / 1000
                // Puissance du radiateur : sa pointe horaire sur la semaine (Wh sur 1 h = W). En dessous de 300 W
                // on n'a jamais vu ce radiateur chauffer a fond : pas d'estimation.
                let peak = energy.filter { $0.room == room.name }.map(\.totalWh).max() ?? 0
                RoomColumn(room: room, todayKWh: kwh, ratedWatts: peak >= 300 ? peak : nil)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct RoomColumn: View {
    let room: Room
    var todayKWh: Double? = nil
    /// Puissance estimee du radiateur (W), deduite de l'historique.
    var ratedWatts: Double? = nil
    @Environment(\.colorScheme) private var scheme
    /// Valeur en cours de glissement (app) : affichee tout de suite, avant meme l'envoi a Intuis.
    @State private var dragTemp: Double?

    var body: some View {
        let shown = dragTemp ?? room.setpoint
        HStack(alignment: .top, spacing: 6) {
            GlassSlider(room: room, dragTemp: $dragTemp).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name)
                    .font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(Ink(scheme).text.opacity(0.85))
                HStack(spacing: 2) {
                    Text(fmt(room.measured)).font(.system(size: 21, weight: .bold, design: .rounded))
                    if room.isHeating { Image(systemName: "flame.fill").font(.system(size: 9)).foregroundStyle(.orange) }
                    if room.openWindow { Image(systemName: "window.vertical.open").font(.system(size: 9)).foregroundStyle(.cyan) }
                }
                .minimumScaleFactor(0.6).lineLimit(1)
                Text("→ \(fmt(shown))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textColor(for: shown ?? 19, scheme))
                Text(dragTemp != nil ? "Réglage…" : (room.mode == "home" ? "Planning" : (room.mode == "manual" ? "Manuel" : room.mode)))
                    .font(.system(size: 9)).foregroundStyle(.secondary)
                if let k = todayKWh {
                    // En direct : le radiateur chauffe-t-il maintenant ? (l'API n'a pas de puissance instantanee,
                    // ses mesures ont 45 a 60 min de retard : on estime avec la puissance habituelle du radiateur)
                    let heating = room.isHeating
                    HStack(spacing: 2) {
                        Image(systemName: "bolt.fill").font(.system(size: 8))
                        Text(powerText(heating: heating)).font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(heating ? Color.orange : Ink(scheme).text.opacity(0.5))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    Text(String(format: "%.1f kWh auj.", k))
                        .font(.system(size: 9)).foregroundStyle(Ink(scheme).text.opacity(0.6))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension RoomColumn {
    /// "0 W" a l'arret, "≈ 1.3 kW" quand ca chauffe (estimation), "chauffe" si la puissance n'est pas encore connue.
    fileprivate func powerText(heating: Bool) -> String {
        guard heating else { return "0 W" }
        guard let w = ratedWatts else { return "chauffe" }
        return w >= 1000 ? String(format: "≈ %.1f kW", w / 1000) : "≈ \(Int((w / 50).rounded()) * 50) W"
    }
}

/// Curseur vertical "verre clair".
/// - Dans l'APP : on le fait glisser (valeur arrondie au 0,5 deg, envoyee au relachement).
/// - Dans le WIDGET du bureau (WidgetKit n'accepte que des clics) : un clic place la poignee.
/// Le petit trait blanc a droite = temperature mesuree.
struct GlassSlider: View {
    let room: Room
    @Binding var dragTemp: Double?
    @Environment(\.colorScheme) private var scheme

    static let minT = 10.0, maxT = 25.0, step = 0.5
    private let knobW: CGFloat = 24, knobH: CGFloat = 12, trackW: CGFloat = 12
    private let r: CGFloat = 4   // coins doux mais forme rectangulaire
    private let values: [Double] = Array(stride(from: 25.0, through: 10.0, by: -0.5)) // haut -> bas
    private let gradient = Gradient(colors: stride(from: 10.0, through: 25.0, by: 1.0).map { Theme.color(for: $0) })

    /// Temperature correspondant a une position verticale (arrondie au 0,5, bornee).
    private func temp(forY y: CGFloat, H: CGFloat) -> Double {
        let L = max(H - knobH, 1)
        let idx = (Double((y - knobH / 2) / L) * Double(values.count) - 0.5).rounded()
        return min(max(Self.maxT - idx * Self.step, Self.minT), Self.maxT)
    }

    var body: some View {
        GeometryReader { geo in
            let H = geo.size.height
            let L = max(H - knobH, 1)
            let n = Double(values.count)
            let sp = dragTemp ?? room.setpoint
            let y: (Double) -> CGFloat = { t in
                let c = min(max(t, Self.minT), Self.maxT)
                return knobH / 2 + CGFloat((Self.maxT - c) / Self.step + 0.5) * L / CGFloat(n)
            }
            let knobY = y(sp ?? Self.minT)
            let ink = Ink(scheme)
            let dark = ink.isDark

            ZStack(alignment: .topLeading) {
                // Piste en verre : fond quasi transparent, bords fondus (pas de trait net)
                RoundedRectangle(cornerRadius: r)
                    .fill(LinearGradient(colors: [ink.tint(dark ? 0.07 : 0.10), ink.tint(dark ? 0.02 : 0.04)], startPoint: .leading, endPoint: .trailing))
                    .overlay(
                        RoundedRectangle(cornerRadius: r)
                            .stroke(LinearGradient(colors: [ink.tint(dark ? 0.22 : 0.30), ink.tint(0.03), ink.tint(dark ? 0.10 : 0.16)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                            .blur(radius: 1.2)
                            .clipShape(RoundedRectangle(cornerRadius: r))
                    )
                    .frame(width: trackW, height: H)
                    .position(x: 13, y: H / 2)

                // Remplissage : degrade froid -> chaud, halo doux et bords adoucis
                RoundedRectangle(cornerRadius: r - 1)
                    .fill(LinearGradient(gradient: gradient, startPoint: .bottom, endPoint: .top))
                    .frame(width: trackW - 3, height: H - 3)
                    .mask(alignment: .bottom) {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8)
                            Rectangle()
                        }
                        .frame(height: max(H - knobY + 6, 0))
                    }
                    .saturation(1.15)
                    .opacity(0.88)
                    .blur(radius: 0.5)
                    .shadow(color: Theme.color(for: sp ?? Self.minT).opacity(0.45), radius: 4)
                    .position(x: 13, y: H / 2)

                // Temperature mesuree : petit repere doux
                if let m = room.measured {
                    RoundedRectangle(cornerRadius: 1).fill(ink.text.opacity(0.9)).frame(width: 7, height: 2)
                        .shadow(color: ink.text.opacity(dark ? 0.5 : 0.25), radius: 2)
                        .position(x: 13 + trackW / 2 + 3, y: y(m))
                }

                // Poignee de verre rectangulaire, contours fondus
                RoundedRectangle(cornerRadius: r)
                    .fill(LinearGradient(colors: dark ? [.white.opacity(0.28), .white.opacity(0.06)] : [.white.opacity(0.98), .white.opacity(0.70)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: r)
                            .stroke(LinearGradient(colors: dark ? [.white.opacity(0.65), .white.opacity(0.10)] : [.black.opacity(0.30), .black.opacity(0.08)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
                            .blur(radius: 0.7)
                            .clipShape(RoundedRectangle(cornerRadius: r))
                    )
                    .overlay(VStack(spacing: 1.5) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(Theme.textColor(for: sp ?? Self.minT, scheme).opacity(0.85)).frame(width: 11, height: 1)
                        }
                    })
                    .shadow(color: .black.opacity(dark ? 0.25 : 0.22), radius: 3, y: 1)
                    .frame(width: knobW, height: knobH)
                    .position(x: 13, y: knobY)

                #if APP_TARGET
                // Glissement : la poignee suit le curseur de la souris, valeur envoyee au relachement
                Color.clear
                    .frame(width: 26, height: H)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let t = temp(forY: v.location.y, H: H)
                            if dragTemp != t {
                                dragTemp = t
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            }
                        }
                        .onEnded { v in
                            let t = temp(forY: v.location.y, H: H)
                            dragTemp = t
                            let id = room.id
                            Task { await Actions.setTemp(roomId: id, temp: t); dragTemp = nil }
                        })
                #else
                // Widget du bureau : zones cliquables invisibles, une par demi-degre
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
                #endif
            }
        }
    }
}

// MARK: - Onglet "Planning" : modes (gauche) + planning de la semaine (droite)

struct PlanningView: View {
    let snap: Snapshot
    var now: Date = Date()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 5) {
                modeButton("Planning", "schedule", "calendar")
                weekendButton
                modeButton("Hors-gel", "hg", "snowflake")
            }
            .frame(width: 80)

            VStack(spacing: 4) {
                if snap.timetable.isEmpty {
                    Spacer()
                    Text("Aucun planning trouvé").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    WeekTimetable(snap: snap, now: now)
                }
                legend
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// Legende : seulement les zones presentes dans le planning affiche.
    private var legend: some View {
        let ranks = snap.zoneRanks()
        let used = Set(snap.timetable.map(\.zoneId))
        let shown = snap.zones.filter { used.contains($0.id) }.sorted { (ranks[$0.id] ?? 0) < (ranks[$1.id] ?? 0) }
        return HStack(spacing: 10) {
            ForEach(shown) { z in
                Button(intent: ApplyZoneIntent(zoneId: z.id)) {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(zoneColor(ranks[z.id] ?? 0.5)).frame(width: 8, height: 8)
                        Text(z.name).font(.system(size: 10, weight: .medium)).lineLimit(1).fixedSize()
                    }
                }.buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 14)
    }

    private func modeButton(_ title: String, _ mode: String, _ icon: String) -> some View {
        Button(intent: SetModeIntent(mode: mode)) { modeLabel(title, icon, active: snap.thermMode == mode) }
            .buttonStyle(.plain)
    }

    /// Weekend a 3 etats : normal -> coupe des samedi 17h30 -> coupe des vendredi 17h30 -> normal.
    private var weekendButton: some View {
        let level = Weekend.offZoneId(snap.zones).map { Weekend.level(snap.timetable, off: $0) } ?? 0
        let sub: String? = level == 2 ? "dès ven. 17h30" : (level == 1 ? "dès sam. 17h30" : nil)
        return Button(intent: WeekendIntent()) { modeLabel("Weekend", "house.slash", active: level > 0, subtitle: sub) }
            .buttonStyle(.plain)
    }

    private func modeLabel(_ title: String, _ icon: String, active: Bool, subtitle: String? = nil) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10)).frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                if let subtitle {
                    Text(subtitle).font(.system(size: 8)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8)
            .fill(active ? Color.accentColor : Ink(scheme).tint(0.10)))
        .foregroundStyle(active ? Color.white : Ink(scheme).text)
    }
}

/// Couleur d'une zone : repartie sur la palette selon son rang de temperature (toutes distinctes).
func zoneColor(_ rank: Double) -> Color { Theme.color(for: 10 + 15 * rank) }

/// Planning de la semaine : une barre de 24 h par jour (lundi en haut), coloree par zone.
/// Le trait blanc = maintenant (sur la ligne du jour en cours).
struct WeekTimetable: View {
    let snap: Snapshot
    var now: Date = Date()
    @Environment(\.colorScheme) private var scheme
    private static let days = ["L", "M", "M", "J", "V", "S", "D"]

    /// Couleur de la zone a 18 °C (le Comfort+ du matin), pour la plage « je reste ce soir ».
    private func eveningColor(_ ranks: [Int: Double]) -> Color {
        let zone = snap.zones.first { !$0.temps.isEmpty && $0.temps.values.allSatisfy { $0 == Evening.temp } }
        return zoneColor(zone.flatMap { ranks[$0.id] } ?? 0.6)
    }

    var body: some View {
        let ranks = snap.zoneRanks()
        let pos = snap.weekPosition()
        let overlay = Evening.overlay(snap, now: now)
        let nowFrac = Double(pos.weekMinute - pos.day * 1440) / 1440
        VStack(spacing: 2) {
            ForEach(0..<7, id: \.self) { d in
                HStack(spacing: 4) {
                    Text(Self.days[d])
                        .font(.system(size: 8, weight: d == pos.day ? .heavy : .regular))
                        .foregroundStyle(d == pos.day ? Ink(scheme).text : Ink(scheme).text.opacity(0.55))
                        .frame(width: 8)
                    GeometryReader { geo in
                        let W = geo.size.width
                        ZStack(alignment: .topLeading) {
                            ForEach(snap.daySegments(d)) { seg in
                                Rectangle().fill(zoneColor(ranks[seg.zoneId] ?? 0.5))
                                    .frame(width: max(W * (seg.end - seg.start), 0.5))
                                    .offset(x: W * seg.start)
                            }
                            if d == pos.day, let o = overlay {
                                // Bouton « Soir » : 18 °C des 17h30 au lieu de 20h (arme = plus pale avec un liseré)
                                Rectangle().fill(eveningColor(ranks).opacity(o.armed ? 0.6 : 1))
                                    .overlay(Rectangle().stroke(eveningColor(ranks), lineWidth: o.armed ? 1 : 0))
                                    .frame(width: max(W * (o.end - o.start), 0.5))
                                    .offset(x: W * o.start)
                            }
                            if d == pos.day {
                                Rectangle().fill(Ink(scheme).text).frame(width: 1.5)
                                    .shadow(color: Ink(scheme).onText.opacity(0.6), radius: 1)
                                    .offset(x: W * nowFrac - 0.75)
                            }
                        }
                        .frame(width: W, height: geo.size.height, alignment: .topLeading)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 2.5))
                    .opacity(d == pos.day ? 1 : 0.85)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}
