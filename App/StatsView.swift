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

private func hex(_ v: UInt32) -> Color {
    Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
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
    @State private var source = "Local"
    @State private var showServer = false
    @State private var srvURL = ""
    @State private var srvKey = ""
    @State private var srvMsg = ""
    private let refresh = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    /// Au-dela de cet ecart entre deux releves, on considere que l'app etait fermee.
    private static let maxGap: TimeInterval = 15 * 60
    /// Ecart a partir duquel une courbe est coupee (l'historique importe est au pas de 30 min).
    private static let lineGap: TimeInterval = 45 * 60

    private static let neon: [Color] = [hex(0x00E5FF), hex(0xFF3DAE), hex(0xB6FF3B), hex(0xFFB020), hex(0x9B6BFF)]

    var body: some View {
        ZStack {
            background
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if samples.isEmpty {
                        empty
                    } else {
                        kpis
                        temperatureCard
                        outdoorCard
                        modesCard
                        heatingCard
                    }
                }
                .padding(26)
            }
        }
        .frame(minWidth: 820, minHeight: 640)
        .preferredColorScheme(.dark)
        .onAppear { AppMode.standalone(true); reload() }
        .onDisappear { AppMode.standalone(false) }
        .onChange(of: period) { _ in reload() }
        .onReceive(refresh) { _ in reload() }
    }

    /// Serveur de stats s'il est configure (repli sur le CSV local s'il est injoignable), sinon CSV local.
    private func reload() {
        let since = Date().addingTimeInterval(-period.interval)
        // Lecture et analyse du CSV hors du fil principal (30 jours = des dizaines de milliers de lignes) :
        // sinon toute l'interface se fige a chaque actualisation.
        let remote = StatsRemote.isConfigured
        Task {
            if remote {
                do {
                    let s = try await StatsRemote.load(since: since)
                    samples = s; source = "Serveur"
                    return
                } catch {}
            }
            let local = await Task.detached(priority: .userInitiated) { StatsLog.load(since: since) }.value
            samples = local
            source = remote ? "Local · serveur injoignable" : "Local"
        }
    }

    // MARK: Reglages du serveur

    private var serverSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Serveur de stats").font(.system(size: 14, weight: .bold, design: .rounded))
            Text("Facultatif. L'adresse et la clé restent sur ce Mac (jamais dans le code).")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            TextField("Adresse (ex. http://127.0.0.1:8787)", text: $srvURL).textFieldStyle(.roundedBorder)
            SecureField("Clé d'API", text: $srvKey).textFieldStyle(.roundedBorder)
            HStack {
                Button("Enregistrer") {
                    StatsRemote.baseURL = srvURL; StatsRemote.apiKey = srvKey
                    srvMsg = "Enregistré"; reload()
                }
                Button("Tester") {
                    StatsRemote.baseURL = srvURL; StatsRemote.apiKey = srvKey
                    Task {
                        do { try await StatsRemote.test(); srvMsg = "Connexion OK" }
                        catch { srvMsg = error.localizedDescription }
                    }
                }
                Button("Envoyer le CSV local") {
                    StatsRemote.baseURL = srvURL; StatsRemote.apiKey = srvKey
                    Task {
                        do { let r = try await StatsRemote.uploadLocalCSV(); srvMsg = "\(r.added) lignes ajoutées sur \(r.read)"; reload() }
                        catch { srvMsg = error.localizedDescription }
                    }
                }
            }
            if !srvMsg.isEmpty { Text(srvMsg).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
        .padding(16).frame(width: 360)
        .onAppear { srvURL = StatsRemote.baseURL; srvKey = StatsRemote.apiKey; srvMsg = "" }
    }

    // MARK: Decor

    private var background: some View {
        ZStack {
            Theme.background
            Circle().fill(hex(0x1E3CFF).opacity(0.32)).frame(width: 520).blur(radius: 130).offset(x: -300, y: -260)
            Circle().fill(hex(0xFF2E93).opacity(0.20)).frame(width: 460).blur(radius: 130).offset(x: 340, y: 40)
            Circle().fill(hex(0x00E5FF).opacity(0.14)).frame(width: 420).blur(radius: 120).offset(x: -120, y: 420)
        }
        .ignoresSafeArea()
    }

    private func card<Content: View>(_ title: String, _ subtitle: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 17, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 11, design: .rounded)).foregroundStyle(.white.opacity(0.5))
            content().padding(.top, 10)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.09), .white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.04), .white.opacity(0.12)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        )
    }

    // MARK: En-tete

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Statistiques")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, hex(0x00E5FF), hex(0xFF3DAE)], startPoint: .leading, endPoint: .trailing))
                Text("\(samples.count) relevés · \(rooms.count) pièces · \(source)")
                    .font(.system(size: 12, design: .rounded)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(Period.allCases) { p in
                    Button { period = p } label: {
                        Text(p.rawValue)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(period == p ? Color.white.opacity(0.95) : Color.white.opacity(0.09)))
                            .foregroundStyle(period == p ? Color.black : Color.white.opacity(0.75))
                    }.buttonStyle(.plain)
                }
            }
            Button { NSWorkspace.shared.activateFileViewerSelecting([StatsLog.fileURL]) } label: {
                Image(systemName: "tablecells").font(.system(size: 12, weight: .semibold))
                    .padding(8).background(Circle().fill(Color.white.opacity(0.09)))
            }
            .buttonStyle(.plain).help("Afficher le CSV")
            Button { showServer.toggle() } label: {
                Image(systemName: "server.rack").font(.system(size: 12, weight: .semibold))
                    .padding(8).background(Circle().fill(Color.white.opacity(0.09)))
            }
            .buttonStyle(.plain).help("Serveur de stats")
            .popover(isPresented: $showServer) { serverSettings }
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.xyaxis.line").font(.system(size: 40)).foregroundStyle(hex(0x00E5FF))
            Text("Pas encore de données sur cette période").font(.system(size: 17, weight: .bold, design: .rounded))
            Text("Chaque actualisation ajoute un relevé (au plus toutes les 5 min). Laisse l'app tourner.")
                .font(.system(size: 12, design: .rounded)).foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity).padding(.top, 120)
    }

    // MARK: Donnees communes

    private var rooms: [String] {
        var seen: [String] = []
        for s in samples where !seen.contains(s.room) { seen.append(s.room) }
        return seen
    }

    private func roomColor(_ room: String) -> Color {
        Self.neon[(rooms.firstIndex(of: room) ?? 0) % Self.neon.count]
    }

    private var domain: ClosedRange<Date> { Date().addingTimeInterval(-period.interval)...Date() }

    private var xFormat: Date.FormatStyle {
        (period == .hour || period == .day) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).day()
    }

    private func rows(_ room: String) -> [Sample] { samples.filter { $0.room == room } }

    // MARK: KPI

    private var kpis: some View {
        HStack(spacing: 12) {
            ForEach(rooms, id: \.self) { room in
                let r = rows(room)
                let temps = r.compactMap(\.measured)
                let last = r.last?.measured
                let c = last.map { Theme.color(for: $0) } ?? .white
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(roomColor(room)).frame(width: 7, height: 7).shadow(color: roomColor(room), radius: 4)
                        Text(room).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    }
                    Text(last.map { String(format: "%.1f°", $0) } ?? "–")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(c).shadow(color: c.opacity(0.55), radius: 10)
                    if let lo = temps.min(), let hi = temps.max() {
                        Text(String(format: "↓ %.1f°   ↑ %.1f°", lo, hi))
                            .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(c.opacity(0.35), lineWidth: 1)))
            }
            if let o = samples.last(where: { $0.outdoor != nil })?.outdoor {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Extérieur", systemImage: "thermometer.sun")
                        .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75))
                    Text(String(format: "%.1f°", o))
                        .font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 1)))
            }
        }
    }

    // MARK: Temperatures

    private struct Pt: Identifiable {
        let date: Date
        let room: String
        let value: Double
        let series: String
        var id: String { "\(series)|\(date.timeIntervalSince1970)" }
    }

    /// Points d'une serie, avec un identifiant de morceau qui change apres un trou (la courbe est alors coupee).
    private func points(_ value: (Sample) -> Double?, prefix: String) -> [Pt] {
        var out: [Pt] = []
        for room in rooms {
            var chunk = 0
            var prev: Date?
            for s in rows(room) {
                guard let v = value(s) else { continue }
                if let p = prev, s.date.timeIntervalSince(p) > Self.lineGap { chunk += 1 }
                prev = s.date
                out.append(Pt(date: s.date, room: room, value: v, series: "\(prefix)-\(room)-\(chunk)"))
            }
        }
        return thin(out)
    }

    /// Nombre maximal de points par courbe : au-dela, l'ecran ne gagne rien et les graphiques saccadent.
    private static let maxPointsPerSeries = 360

    /// Reduit chaque courbe a ~360 points en moyennant par tranche de temps.
    private func thin(_ pts: [Pt]) -> [Pt] {
        let bucket = period.interval / Double(Self.maxPointsPerSeries)
        guard bucket > 120, pts.count > Self.maxPointsPerSeries else { return pts }
        var out: [Pt] = []
        var cur: (key: String, slot: Int, sum: Double, n: Int, t: Double, room: String, series: String)?
        func flush() {
            guard let c = cur else { return }
            out.append(Pt(date: Date(timeIntervalSince1970: c.t / Double(c.n)), room: c.room,
                          value: c.sum / Double(c.n), series: c.series))
        }
        for p in pts {
            let slot = Int(p.date.timeIntervalSince1970 / bucket)
            if let c = cur, c.series == p.series, c.slot == slot {
                cur = (c.key, c.slot, c.sum + p.value, c.n + 1, c.t + p.date.timeIntervalSince1970, c.room, c.series)
            } else {
                flush()
                cur = (p.series, slot, p.value, 1, p.date.timeIntervalSince1970, p.room, p.series)
            }
        }
        flush()
        return out
    }

    private var outdoorPoints: [Pt] {
        var out: [Pt] = []
        var seen = Set<Date>()
        var chunk = 0
        var prev: Date?
        for s in samples where s.outdoor != nil && seen.insert(s.date).inserted {
            if let p = prev, s.date.timeIntervalSince(p) > Self.lineGap { chunk += 1 }
            prev = s.date
            out.append(Pt(date: s.date, room: "Extérieur", value: s.outdoor!, series: "ext-\(chunk)"))
        }
        return thin(out)
    }

    private func nearest(_ room: String, to date: Date) -> Sample? {
        rows(room).min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
            .flatMap { abs($0.date.timeIntervalSince(date)) < 3600 ? $0 : nil }
    }

    private var temperatureCard: some View {
        let measured = points(\.measured, prefix: "m")
        let setpoints = points(\.setpoint, prefix: "c")
        let outdoor = outdoorPoints
        let allTemps = measured.map(\.value) + setpoints.map(\.value)
        let lo = max((allTemps.min() ?? 10) - 1, 0), hi = (allTemps.max() ?? 25) + 1
        let sky = hex(0x7DD3FC)

        // L'exterieur a sa propre echelle (axe de droite) : ses valeurs sont ramenees dans la hauteur du graphe
        // des pieces par une transformation lineaire, sans modifier l'axe de gauche.
        var oMin = (outdoor.map(\.value).min() ?? 0) - 1
        var oMax = (outdoor.map(\.value).max() ?? 10) + 1
        if oMax - oMin < 4 { let mid = (oMin + oMax) / 2; oMin = mid - 2; oMax = mid + 2 }
        func toChart(_ v: Double) -> Double { lo + (v - oMin) / (oMax - oMin) * (hi - lo) }
        func fromChart(_ y: Double) -> Double { oMin + (y - lo) / (hi - lo) * (oMax - oMin) }
        let step = (oMax - oMin) <= 6 ? 1.0 : ((oMax - oMin) <= 12 ? 2.0 : 5.0)
        let outdoorTicks = stride(from: (oMin / step).rounded(.up) * step, through: oMax, by: step).map(toChart)

        return card("Températures", outdoor.isEmpty
                    ? "Courbe pleine : mesurée · pointillé : consigne · survole pour le détail"
                    : "Courbe pleine : mesurée · tirets : consigne · points bleus : extérieur (échelle à droite)") {
          VStack(alignment: .leading, spacing: 8) {
            legend(rooms.map { (roomColor($0), $0) } + (outdoor.isEmpty ? [] : [(sky, "Extérieur")]))
            Hover { selection in
            Chart {
                ForEach(measured) { p in
                    AreaMark(x: .value("Heure", p.date), yStart: .value("min", lo), yEnd: .value("°C", p.value), series: .value("s", "a" + p.series))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(LinearGradient(colors: [roomColor(p.room).opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
                }
                ForEach(setpoints) { p in
                    LineMark(x: .value("Heure", p.date), y: .value("°C", p.value), series: .value("s", p.series))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(roomColor(p.room).opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                }
                ForEach(outdoor) { p in
                    LineMark(x: .value("Heure", p.date), y: .value("Ext. (échelle droite)", toChart(p.value)), series: .value("s", p.series))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(sky.opacity(0.9))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5]))
                }
                ForEach(measured) { p in
                    LineMark(x: .value("Heure", p.date), y: .value("°C", p.value), series: .value("s", p.series))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(roomColor(p.room))
                        .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                        .shadow(color: roomColor(p.room).opacity(0.8), radius: 6)
                }
                if let sel = selection.wrappedValue {
                    RuleMark(x: .value("Sélection", sel))
                        .foregroundStyle(.white.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            tooltip(sel)
                        }
                    ForEach(rooms, id: \.self) { room in
                        if let s = nearest(room, to: sel), let t = s.measured {
                            PointMark(x: .value("Heure", s.date), y: .value("°C", t))
                                .symbolSize(230).foregroundStyle(roomColor(room).opacity(0.28))
                            PointMark(x: .value("Heure", s.date), y: .value("°C", t))
                                .symbolSize(60).foregroundStyle(.white)
                        }
                    }
                }
            }
            .chartXScale(domain: domain)
            .chartYScale(domain: lo...hi)
            .chartXSelection(value: selection)
            .transaction { $0.animation = nil }
            .chartXAxis { axisX }
            .chartYAxis {
                axisY("°")
                AxisMarks(position: .trailing, values: outdoorTicks) { v in
                    AxisValueLabel {
                        if let y = v.as(Double.self) {
                            Text(String(format: "%.0f°", fromChart(y))).foregroundStyle(sky.opacity(0.85))
                        }
                    }
                }
            }
            .frame(height: 280)
            }
          }
        }
    }

    // MARK: Exterieur

    private var outdoorCard: some View {
        let pts = outdoorPoints
        let vals = pts.map(\.value)
        let sky = hex(0x7DD3FC)
        let lo = (vals.min() ?? 0) - 1, hi = (vals.max() ?? 10) + 1
        let subtitle = vals.isEmpty
            ? "Pas encore de relevé extérieur sur cette période"
            : String(format: "↓ %.1f°   ↑ %.1f°   moy. %.1f°", vals.min()!, vals.max()!, vals.reduce(0, +) / Double(vals.count))
        return card("Température extérieure", subtitle) {
            if pts.isEmpty {
                Text("Les relevés extérieurs sont enregistrés à chaque actualisation, ils arrivent 🌤️")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                Hover { selection in
                    Chart {
                        ForEach(pts) { p in
                            AreaMark(x: .value("Heure", p.date), yStart: .value("min", lo), yEnd: .value("°C", p.value), series: .value("s", "a" + p.series))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(LinearGradient(colors: [sky.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                        }
                        ForEach(pts) { p in
                            LineMark(x: .value("Heure", p.date), y: .value("°C", p.value), series: .value("s", p.series))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(sky)
                                .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                                .shadow(color: sky.opacity(0.8), radius: 6)
                        }
                        if let sel = selection.wrappedValue,
                           let near = pts.min(by: { abs($0.date.timeIntervalSince(sel)) < abs($1.date.timeIntervalSince(sel)) }),
                           abs(near.date.timeIntervalSince(sel)) < 3600 {
                            RuleMark(x: .value("Sélection", near.date))
                                .foregroundStyle(.white.opacity(0.3))
                                .lineStyle(StrokeStyle(lineWidth: 1))
                                .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                    tipBox(near.date.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()),
                                           lines: [(sky, String(format: "Extérieur  %.1f°", near.value))])
                                }
                            PointMark(x: .value("Heure", near.date), y: .value("°C", near.value))
                                .symbolSize(230).foregroundStyle(sky.opacity(0.28))
                            PointMark(x: .value("Heure", near.date), y: .value("°C", near.value))
                                .symbolSize(60).foregroundStyle(.white)
                        }
                    }
                    .chartXSelection(value: selection)
                    .transaction { $0.animation = nil }
                    .chartXScale(domain: domain)
                    .chartYScale(domain: lo...hi)
                    .chartXAxis { axisX }
                    .chartYAxis { axisY("°") }
                    .frame(height: 200)
                }
            }
        }
    }

    /// Legende maison (la legende native recolore les barres au survol).
    private func legend(_ items: [(Color, String)]) -> some View {
        HStack(spacing: 14) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 5) {
                    Circle().fill(items[i].0).frame(width: 7, height: 7)
                    Text(items[i].1).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                }
            }
        }
    }

    private func hoursText(_ h: Double) -> String {
        let m = Int((h * 60).rounded())
        return m >= 60 ? "\(m / 60) h \(String(format: "%02d", m % 60))" : "\(m) min"
    }

    /// Petite bulle de survol : un titre et des lignes (pastille de couleur + texte).
    private func tipBox(_ title: String, lines: [(Color, String)]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            ForEach(lines.indices, id: \.self) { i in
                HStack(spacing: 5) {
                    Circle().fill(lines[i].0).frame(width: 6, height: 6)
                    Text(lines[i].1).font(.system(size: 11, weight: .semibold, design: .rounded))
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private func tooltip(_ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(date.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()))
                .font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            ForEach(rooms, id: \.self) { room in
                if let s = nearest(room, to: date), let t = s.measured {
                    HStack(spacing: 5) {
                        Circle().fill(roomColor(room)).frame(width: 6, height: 6)
                        Text(String(format: "%@  %.1f°", room, t))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                        if let sp = s.setpoint {
                            Text(String(format: "→ %.1f°", sp)).font(.system(size: 10, design: .rounded)).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                }
            }
            if let o = samples.filter({ $0.outdoor != nil })
                .min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }),
               abs(o.date.timeIntervalSince(date)) < 3600, let t = o.outdoor {
                HStack(spacing: 5) {
                    Circle().fill(hex(0x7DD3FC)).frame(width: 6, height: 6)
                    Text(String(format: "Extérieur  %.1f°", t)).font(.system(size: 11, weight: .semibold, design: .rounded))
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var axisX: some AxisContent {
        AxisMarks(values: .automatic(desiredCount: 6)) { _ in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.06))
            AxisValueLabel(format: xFormat).foregroundStyle(.white.opacity(0.5))
        }
    }

    private func axisY(_ suffix: String) -> some AxisContent {
        AxisMarks(position: .leading) { v in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.08))
            AxisValueLabel {
                if let d = v.as(Double.self) { Text("\(Int(d))\(suffix)").foregroundStyle(.white.opacity(0.5)) }
            }
        }
    }

    // MARK: Modes

    private struct Segment: Identifiable {
        let room: String
        let start: Date
        let end: Date
        let label: String
        var id: String { "\(room)|\(start.timeIntervalSince1970)|\(label)" }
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

    /// Rang (froid -> chaud) de chaque zone du planning, par nom : sert a reprendre les couleurs de l'onglet Planning.
    private func zoneRankByName() -> [String: Double] {
        guard let snap = Store.shared.snapshot else { return [:] }
        let ranks = snap.zoneRanks()
        var out: [String: Double] = [:]
        for z in snap.zones { out[z.name.lowercased()] = ranks[z.id] }
        return out
    }

    /// Zones du planning : meme couleur que dans le widget (zoneColor). Les autres libelles ont une couleur fixe.
    private func modeColor(_ label: String, ranks: [String: Double]) -> Color {
        if let r = ranks[label.lowercased()] { return zoneColor(r) }
        switch label.lowercased() {
        case "manuel": return hex(0xFF3DAE)
        case "hors-gel": return hex(0x00C8FF)
        case "éteint": return hex(0x444B5C)
        case "inconnu": return .white.opacity(0.14)
        default: return hex(0x9B6BFF)
        }
    }

    private var segments: [Segment] {
        var out: [Segment] = []
        for room in rooms {
            let r = rows(room)
            for (i, s) in r.enumerated() {
                let next = i + 1 < r.count ? r[i + 1].date : Date()
                // historique importe : un point = 30 min ; releves de l'app : on coupe apres 15 min
                let span = s.roomMode.isEmpty ? 1800 : Self.maxGap
                let end = min(next, s.date.addingTimeInterval(span))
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

    private var modesCard: some View {
        let segs = segments
        let ranks = zoneRankByName()
        var labels: [String] = []
        for s in segs where !labels.contains(s.label) { labels.append(s.label) }
        return card("Modes", "Zone du planning, réglage manuel, absent ou hors-gel, pièce par pièce") {
          VStack(alignment: .leading, spacing: 8) {
            legend(labels.map { (modeColor($0, ranks: ranks), $0) })
            Hover { selection in
            Chart {
                ForEach(segs) { seg in
                    BarMark(xStart: .value("Début", seg.start), xEnd: .value("Fin", seg.end),
                            y: .value("Pièce", seg.room), height: .fixed(24))
                        .foregroundStyle(modeColor(seg.label, ranks: ranks))
                        .cornerRadius(7)
                }
                if let sel = selection.wrappedValue {
                    let here = rooms.compactMap { room in
                        segs.first { $0.room == room && $0.start <= sel && sel <= $0.end }
                    }
                    RuleMark(x: .value("Sélection", sel))
                        .foregroundStyle(.white.opacity(0.3))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            tipBox(sel.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()),
                                   lines: here.map { (modeColor($0.label, ranks: ranks), "\($0.room)  \($0.label)") })
                        }
                    ForEach(here) { seg in
                        PointMark(x: .value("Sélection", sel), y: .value("Pièce", seg.room))
                            .symbolSize(80).foregroundStyle(.white)
                    }
                }
            }
            .chartXSelection(value: selection)
            .transaction { $0.animation = nil }
            .chartXScale(domain: domain)
            .chartXAxis { axisX }
            .chartYAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(.white.opacity(0.7)) } }
            .frame(height: CGFloat(max(rooms.count, 1)) * 40 + 40)
            }
          }
        }
    }

    // MARK: Chauffe

    private struct HeatDay: Identifiable {
        let day: Date
        let room: String
        let hours: Double
        /// Identifiant stable (un UUID change a chaque redessin et fait clignoter les barres au survol).
        var id: String { "\(day.timeIntervalSince1970)|\(room)" }
    }

    /// Heures de chauffe estimees : temps ou la consigne depassait la mesure de plus de 0,2 degre.
    private var heatByDay: [HeatDay] {
        let cal = Calendar.current
        var acc: [String: Double] = [:]   // "jour|piece" -> secondes
        var days: [String: Date] = [:]
        for room in rooms {
            let r = rows(room)
            for (i, s) in r.enumerated() where s.heating {
                let next = i + 1 < r.count ? r[i + 1].date : Date()
                let span = s.roomMode.isEmpty ? 1800 : Self.maxGap
                let secs = min(next.timeIntervalSince(s.date), span)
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

    private var heatingCard: some View {
        let data = heatByDay
        return card("Temps de chauffe", "Estimé : consigne > mesure + 0,2 °C (l'API ne donne pas la consommation)") {
            if data.isEmpty {
                Text("Aucune chauffe sur cette période 🧊")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
              VStack(alignment: .leading, spacing: 8) {
                legend(rooms.map { (roomColor($0), $0) })
                Hover { selection in
                Chart {
                    ForEach(data) { h in
                        BarMark(x: .value("Jour", h.day, unit: .day), y: .value("Heures", h.hours))
                            .foregroundStyle(roomColor(h.room))
                            .cornerRadius(6)
                    }
                    if let sel = selection.wrappedValue {
                        let day = Calendar.current.startOfDay(for: sel)
                        let dayRows = data.filter { $0.day == day }
                        RuleMark(x: .value("Jour", day, unit: .day))
                            .foregroundStyle(.white.opacity(0.25))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                            .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                tipBox(day.formatted(.dateTime.weekday(.abbreviated).day().month()),
                                       lines: dayRows.isEmpty ? [(.white.opacity(0.4), "Pas de chauffe")]
                                       : dayRows.map { (roomColor($0.room), "\($0.room)  \(hoursText($0.hours))") })
                            }
                        if !dayRows.isEmpty {
                            PointMark(x: .value("Jour", day, unit: .day), y: .value("Heures", dayRows.map(\.hours).reduce(0, +)))
                                .symbolSize(70).foregroundStyle(.white)
                        }
                    }
                }
                .chartXSelection(value: selection)
                .transaction { $0.animation = nil }   // pas d'animation au survol
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated).day()).foregroundStyle(.white.opacity(0.5))
                    }
                }
                .chartYAxis { axisY("h") }
                .frame(height: 200)
                }
              }
            }
        }
    }
}

/// Porte l'etat de survol d'UN graphe : survoler ne redessine que ce graphe, pas toute la fenetre
/// (le fond flou et les autres cartes clignotaient quand l'etat vivait dans la vue parente).
private struct Hover<Content: View>: View {
    @State private var value: Date?
    private let content: (Binding<Date?>) -> Content
    init(@ViewBuilder _ content: @escaping (Binding<Date?>) -> Content) { self.content = content }
    var body: some View { content($value) }
}
