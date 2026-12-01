import SwiftUI
import Charts
import AppKit

/// L'app vit dans la barre des menus (sans Dock). Tant que la fenetre de stats est ouverte, elle devient
/// une vraie application : icone dans le Dock, Cmd+Tab, focus clavier. A la fermeture, retour en mode discret.
enum AppMode {
    static func standalone(_ on: Bool) {
        NSApp.setActivationPolicy(on ? .regular : .accessory)
        if on {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.identifier?.rawValue.contains("stats") == true }?.makeKeyAndOrderFront(nil)
        }
    }
}

/// Fenetre de statistiques : lit l'historique CSV (Shared/StatsLog.swift) et trace des graphiques.
struct StatsView: View {
    enum Period: String, CaseIterable, Identifiable {
        case hour = "1 h", day = "24 h", week = "7 jours", month = "30 jours"
        var id: String { rawValue }
        var interval: TimeInterval {
            switch self { case .hour: 3_600; case .day: 86_400; case .week: 7 * 86_400; case .month: 30 * 86_400 }
        }
    }

    @State private var period: Period = .day
    @State private var samples: [Sample] = []
    private let refresh = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    /// Au-dela de cet ecart entre deux releves, on considere que l'app etait fermee.
    private static let maxGap: TimeInterval = 15 * 60

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if samples.isEmpty {
                empty
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        temperatureChart
                        modesChart
                        heatingChart
                    }
                    .padding(20)
                }
            }
        }
        .frame(minWidth: 720, minHeight: 560)
        .preferredColorScheme(.dark)
        .onAppear { AppMode.standalone(true); reload() }
        .onDisappear { AppMode.standalone(false) }
        .onChange(of: period) { _ in reload() }
        .onReceive(refresh) { _ in reload() }
    }

    private func reload() {
        samples = StatsLog.load(since: Date().addingTimeInterval(-period.interval))
    }

    // MARK: En-tete

    private var header: some View {
        HStack {
            Picker("Période", selection: $period) {
                ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 320)
            Spacer()
            Text("\(samples.count) relevés").font(.caption).foregroundStyle(.secondary)
            Button("Afficher le CSV") { NSWorkspace.shared.activateFileViewerSelecting([StatsLog.fileURL]) }
        }
        .padding(12)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.xyaxis.line").font(.system(size: 34)).foregroundStyle(.secondary)
            Text("Pas encore de données sur cette période").font(.headline)
            Text("Chaque actualisation ajoute un relevé (au plus toutes les 5 min). Laisse l'app tourner.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Temperatures

    private var rooms: [String] {
        var seen: [String] = []
        for s in samples where !seen.contains(s.room) { seen.append(s.room) }
        return seen
    }

    private var domain: ClosedRange<Date> { Date().addingTimeInterval(-period.interval)...Date() }

    private var temperatureChart: some View {
        section("Températures", "Trait plein : mesurée · pointillé : consigne · gris : extérieur") {
            Chart {
                ForEach(samples) { s in
                    if let t = s.measured {
                        LineMark(x: .value("Heure", s.date), y: .value("°C", t), series: .value("Série", "m-" + s.room))
                            .foregroundStyle(by: .value("Pièce", s.room))
                    }
                }
                ForEach(samples) { s in
                    if let t = s.setpoint {
                        LineMark(x: .value("Heure", s.date), y: .value("°C", t), series: .value("Série", "c-" + s.room))
                            .foregroundStyle(by: .value("Pièce", s.room))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .opacity(0.7)
                    }
                }
                ForEach(outdoorSamples) { s in
                    if let t = s.outdoor {
                        LineMark(x: .value("Heure", s.date), y: .value("°C", t), series: .value("Série", "ext"))
                            .foregroundStyle(.gray)
                            .lineStyle(StrokeStyle(lineWidth: 1))
                    }
                }
            }
            .chartXScale(domain: domain)
            .chartYAxisLabel("°C")
            .frame(height: 230)
        }
    }

    /// Un seul releve par instant pour la courbe exterieure (sinon une ligne par piece).
    private var outdoorSamples: [Sample] {
        var seen = Set<Date>()
        return samples.filter { seen.insert($0.date).inserted }
    }

    // MARK: Modes

    private struct Segment: Identifiable {
        let id = UUID()
        let room: String
        let start: Date
        let end: Date
        let label: String
    }

    /// Libelle du mode d'une piece a un releve : manuel, absent, hors-gel, ou zone du planning.
    private func label(_ s: Sample) -> String {
        if s.roomMode.isEmpty { return "Inconnu" }   // historique importe depuis l'API : pas de mode
        if s.homeMode == "away" { return "Absent" }
        if s.homeMode == "hg" { return "Hors-gel" }
        switch s.roomMode {
        case "manual": return "Manuel"
        case "off": return "Éteint"
        case "away": return "Absent"
        case "hg": return "Hors-gel"
        default: return s.zone.isEmpty ? "Planning" : s.zone
        }
    }

    private var segments: [Segment] {
        var out: [Segment] = []
        for room in rooms {
            let rows = samples.filter { $0.room == room }
            for (i, s) in rows.enumerated() {
                let next = i + 1 < rows.count ? rows[i + 1].date : Date()
                let end = min(next, s.date.addingTimeInterval(Self.maxGap))
                let l = label(s)
                if let last = out.last, last.room == room, last.label == l, last.end >= s.date.addingTimeInterval(-1) {
                    out[out.count - 1] = Segment(room: room, start: last.start, end: end, label: l)
                } else {
                    out.append(Segment(room: room, start: s.date, end: end, label: l))
                }
            }
        }
        return out
    }

    private var modesChart: some View {
        section("Modes", "Zone du planning, réglage manuel, absent ou hors-gel, pièce par pièce") {
            Chart(segments) { seg in
                BarMark(xStart: .value("Début", seg.start), xEnd: .value("Fin", seg.end),
                        y: .value("Pièce", seg.room), height: .fixed(22))
                    .foregroundStyle(by: .value("Mode", seg.label))
            }
            .chartXScale(domain: domain)
            .frame(height: CGFloat(max(rooms.count, 1)) * 38 + 50)
        }
    }

    // MARK: Chauffe

    private struct HeatDay: Identifiable {
        let id = UUID()
        let day: Date
        let room: String
        let hours: Double
    }

    /// Heures de chauffe estimees : temps ou la consigne depassait la mesure de plus de 0,2 degre.
    private var heatByDay: [HeatDay] {
        let cal = Calendar.current
        var acc: [String: Double] = [:]   // "jour|piece" -> secondes
        var days: [String: Date] = [:]
        for room in rooms {
            let rows = samples.filter { $0.room == room }
            for (i, s) in rows.enumerated() where s.heating {
                let next = i + 1 < rows.count ? rows[i + 1].date : Date()
                let secs = min(next.timeIntervalSince(s.date), Self.maxGap)
                let day = cal.startOfDay(for: s.date)
                let key = "\(day.timeIntervalSince1970)|\(room)"
                acc[key, default: 0] += secs
                days[key] = day
            }
        }
        return acc.compactMap { key, secs in
            guard let day = days[key] else { return nil }
            return HeatDay(day: day, room: String(key.split(separator: "|", maxSplits: 1)[1]), hours: secs / 3600)
        }
        .sorted { $0.day < $1.day }
    }

    private var heatingChart: some View {
        section("Temps de chauffe", "Estimé : consigne > mesure + 0,2 °C (l'API ne donne pas la consommation)") {
            Chart(heatByDay) { h in
                BarMark(x: .value("Jour", h.day, unit: .day), y: .value("Heures", h.hours))
                    .foregroundStyle(by: .value("Pièce", h.room))
            }
            .chartYAxisLabel("heures")
            .frame(height: 200)
        }
    }

    // MARK: Utilitaire

    private func section<Content: View>(_ title: String, _ subtitle: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
            content().padding(.top, 6)
        }
    }
}
