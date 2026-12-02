import SwiftUI
import Charts

// MARK: - Styles partages

/// Libelles et couleurs des modes (memes couleurs que l'onglet Planning du widget).
enum ModeStyle {
    /// Libelle du mode d'une piece a un releve : manuel, absent, hors-gel, ou zone du planning.
    static func label(_ s: Sample) -> String {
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

    /// Rang (froid -> chaud) de chaque zone du planning, par nom.
    static func zoneRanks() -> [String: Double] {
        guard let snap = Store.shared.snapshot else { return [:] }
        let ranks = snap.zoneRanks()
        var out: [String: Double] = [:]
        for z in snap.zones { out[z.name.lowercased()] = ranks[z.id] }
        return out
    }

    static func color(_ label: String, ranks: [String: Double]) -> Color {
        if let r = ranks[label.lowercased()] { return zoneColor(r) }
        switch label.lowercased() {
        case "manuel": return hex(0xFF3DAE)
        case "hors-gel": return hex(0x00C8FF)
        case "éteint": return hex(0x444B5C)
        case "inconnu": return .white.opacity(0.14)
        default: return hex(0x9B6BFF)
        }
    }
}

/// Carte en verre.
struct GlassCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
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
}

struct Legend: View {
    let items: [(Color, String)]
    var body: some View {
        HStack(spacing: 14) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 5) {
                    Circle().fill(items[i].0).frame(width: 7, height: 7)
                    Text(items[i].1).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                }
            }
        }
    }
}

struct TipBox: View {
    let title: String
    let lines: [(Color, String)]
    var body: some View {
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
}

private struct EmptyNote: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, minHeight: 90)
    }
}

// MARK: - Graphiques supplementaires

/// Tous les graphiques calcules a partir des releves : ecart a la consigne, interieur/exterieur, journee type,
/// heures de chauffe, repartition des modes, chauffe selon le froid, refroidissement, presence, Wi-Fi.
struct InsightsView: View {
    let samples: [Sample]
    let period: StatsView.Period
    let rooms: [String]
    let roomColor: (String) -> Color

    private static let sky = hex(0x7DD3FC)
    private static let lineGap: TimeInterval = 45 * 60
    private static let maxGap: TimeInterval = 15 * 60
    private static let maxPoints = 360

    private var domain: ClosedRange<Date> { Date().addingTimeInterval(-period.interval)...Date() }
    private var xFormat: Date.FormatStyle {
        (period == .hour || period == .day) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).day()
    }
    private var byRoom: [String: [Sample]] { Dictionary(grouping: samples, by: \.room) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            gapCard
            deltaCard
            dayProfileCard
            heatingHoursCard
            modeShareCard
            heatVsOutdoorCard
            coolingCard
            presenceCard
            anticipationCard
            wifiCard
        }
    }

    // MARK: Outils

    private struct P: Identifiable {
        let date: Date
        let room: String
        let value: Double
        let series: String
        var id: String { "\(series)|\(date.timeIntervalSince1970)" }
    }

    /// Duree representee par un releve : jusqu'au suivant, plafonnee (trou = app fermee).
    private func weight(_ s: Sample, next: Date?) -> TimeInterval {
        let span: TimeInterval = s.roomMode.isEmpty ? 1800 : Self.maxGap
        return min((next ?? Date()).timeIntervalSince(s.date), span)
    }

    /// Une valeur par releve, avec un identifiant de morceau qui change apres un trou ; limite le nombre de points.
    private func series(_ value: (Sample) -> Double?, prefix: String, filter: (Sample) -> Bool = { _ in true }) -> [P] {
        var out: [P] = []
        let groups = byRoom
        for room in rooms {
            var chunk = 0
            var prev: Date?
            var pts: [P] = []
            for s in groups[room] ?? [] where filter(s) {
                guard let v = value(s) else { continue }
                if let p = prev, s.date.timeIntervalSince(p) > Self.lineGap { chunk += 1 }
                prev = s.date
                pts.append(P(date: s.date, room: room, value: v, series: "\(prefix)-\(room)-\(chunk)"))
            }
            out += thin(pts)
        }
        return out
    }

    private func thin(_ pts: [P]) -> [P] {
        guard pts.count > Self.maxPoints else { return pts }
        let step = Double(pts.count) / Double(Self.maxPoints)
        return stride(from: 0.0, to: Double(pts.count), by: step).map { pts[Int($0)] }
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
                if let d = v.as(Double.self) { Text("\(Int(d.rounded()))\(suffix)").foregroundStyle(.white.opacity(0.5)) }
            }
        }
    }

    private var axisHour: some AxisContent {
        AxisMarks(values: .stride(by: 3)) { v in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.06))
            AxisValueLabel {
                if let h = v.as(Int.self) { Text("\(h)h").foregroundStyle(.white.opacity(0.5)) }
            }
        }
    }

    private var roomLegend: [(Color, String)] { rooms.map { (roomColor($0), $0) } }

    private func nearest(_ pts: [P], _ room: String, to date: Date) -> P? {
        let closest = pts.filter { $0.room == room }
            .min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        return closest.flatMap { abs($0.date.timeIntervalSince(date)) < 3600 ? $0 : nil }
    }

    // MARK: 1. Ecart a la consigne

    private var gapCard: some View {
        // Seulement quand une consigne de chauffe est active (>= 15 degres), sinon l'ecart n'a pas de sens
        let pts = series({ s in
            guard let m = s.measured, let sp = s.setpoint else { return nil }
            return m - sp
        }, prefix: "g", filter: { ($0.setpoint ?? 0) >= 15 })
        return GlassCard(title: "Écart à la consigne",
                         subtitle: "Mesurée − consigne quand le chauffage est demandé (≥ 15 °). Au-dessus de 0 : plus chaud que voulu.") {
            if pts.isEmpty {
                EmptyNote(text: "Aucune consigne de chauffe sur cette période 🧊")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: roomLegend)
                    Hover { selection in
                        Chart {
                            RuleMark(y: .value("Consigne", 0))
                                .foregroundStyle(.white.opacity(0.35)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            ForEach(pts) { p in
                                LineMark(x: .value("Heure", p.date), y: .value("Écart", p.value), series: .value("s", p.series))
                                    .interpolationMethod(.catmullRom)
                                    .foregroundStyle(roomColor(p.room))
                                    .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                                    .shadow(color: roomColor(p.room).opacity(0.7), radius: 5)
                            }
                            if let sel = selection.wrappedValue {
                                RuleMark(x: .value("Sélection", sel)).foregroundStyle(.white.opacity(0.3))
                                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                        TipBox(title: sel.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()),
                                               lines: rooms.compactMap { r in
                                                   nearest(pts, r, to: sel).map { (roomColor(r), String(format: "%@  %+.1f°", r, $0.value)) }
                                               })
                                    }
                                ForEach(rooms, id: \.self) { r in
                                    if let p = nearest(pts, r, to: sel) {
                                        PointMark(x: .value("Heure", p.date), y: .value("Écart", p.value))
                                            .symbolSize(60).foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                        .chartXSelection(value: selection)
                        .transaction { $0.animation = nil }
                        .chartXScale(domain: domain)
                        .chartXAxis { axisX }
                        .chartYAxis { axisY("°") }
                        .frame(height: 220)
                    }
                }
            }
        }
    }

    // MARK: 2. Interieur - exterieur

    private var deltaCard: some View {
        var acc: [Date: (sum: Double, n: Int, out: Double)] = [:]
        for s in samples {
            guard let m = s.measured, let o = s.outdoor else { continue }
            let c = acc[s.date] ?? (0, 0, o)
            acc[s.date] = (c.sum + m, c.n + 1, o)
        }
        let sorted = acc.sorted { $0.key < $1.key }
        var pts: [P] = []
        var chunk = 0
        var prev: Date?
        for (d, v) in sorted {
            if let p = prev, d.timeIntervalSince(p) > Self.lineGap { chunk += 1 }
            prev = d
            pts.append(P(date: d, room: "Δ", value: v.sum / Double(v.n) - v.out, series: "d-\(chunk)"))
        }
        pts = thin(pts)
        let accent = hex(0xFF8A00)
        return GlassCard(title: "Intérieur − extérieur",
                         subtitle: "Écart entre la température moyenne des pièces et l'extérieur : plus il est grand, plus la maison tient la chaleur.") {
            if pts.isEmpty {
                EmptyNote(text: "Pas encore de relevé extérieur sur cette période 🌤️")
            } else {
                Hover { selection in
                    Chart {
                        ForEach(pts) { p in
                            AreaMark(x: .value("Heure", p.date), y: .value("Écart", p.value), series: .value("s", "a" + p.series))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(LinearGradient(colors: [accent.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                        }
                        ForEach(pts) { p in
                            LineMark(x: .value("Heure", p.date), y: .value("Écart", p.value), series: .value("s", p.series))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(accent)
                                .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                                .shadow(color: accent.opacity(0.7), radius: 5)
                        }
                        if let sel = selection.wrappedValue,
                           let near = pts.min(by: { abs($0.date.timeIntervalSince(sel)) < abs($1.date.timeIntervalSince(sel)) }),
                           abs(near.date.timeIntervalSince(sel)) < 3600 {
                            RuleMark(x: .value("Sélection", near.date)).foregroundStyle(.white.opacity(0.3))
                                .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                    TipBox(title: near.date.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()),
                                           lines: [(accent, String(format: "Écart  %+.1f°", near.value))])
                                }
                            PointMark(x: .value("Heure", near.date), y: .value("Écart", near.value))
                                .symbolSize(60).foregroundStyle(.white)
                        }
                    }
                    .chartXSelection(value: selection)
                    .transaction { $0.animation = nil }
                    .chartXScale(domain: domain)
                    .chartXAxis { axisX }
                    .chartYAxis { axisY("°") }
                    .frame(height: 200)
                }
            }
        }
    }

    // MARK: 3. Journee type

    private struct H: Identifiable {
        let hour: Int
        let room: String
        let value: Double
        var id: String { "\(room)|\(hour)" }
    }

    private func hourOf(_ d: Date) -> Int { Calendar.current.component(.hour, from: d) }

    private var dayProfileCard: some View {
        var sums: [String: (Double, Int)] = [:]   // "piece|heure"
        var outSums: [Int: (Double, Int)] = [:]
        for s in samples {
            let h = hourOf(s.date)
            if let m = s.measured { let k = "\(s.room)|\(h)"; let c = sums[k] ?? (0, 0); sums[k] = (c.0 + m, c.1 + 1) }
            if let o = s.outdoor { let c = outSums[h] ?? (0, 0); outSums[h] = (c.0 + o, c.1 + 1) }
        }
        let pts: [H] = rooms.flatMap { room in
            (0..<24).compactMap { h in sums["\(room)|\(h)"].map { H(hour: h, room: room, value: $0.0 / Double($0.1)) } }
        }
        let out: [H] = (0..<24).compactMap { h in outSums[h].map { H(hour: h, room: "Extérieur", value: $0.0 / Double($0.1)) } }
        return GlassCard(title: "Journée type",
                         subtitle: "Température moyenne heure par heure sur la période : montre quand chaque pièce chauffe et se refroidit.") {
            if pts.isEmpty {
                EmptyNote(text: "Pas encore de données")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: roomLegend + (out.isEmpty ? [] : [(Self.sky, "Extérieur")]))
                    Chart {
                        ForEach(pts) { p in
                            LineMark(x: .value("Heure", p.hour), y: .value("°C", p.value), series: .value("Pièce", p.room))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(roomColor(p.room))
                                .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round))
                                .shadow(color: roomColor(p.room).opacity(0.6), radius: 4)
                        }
                        ForEach(out) { p in
                            LineMark(x: .value("Heure", p.hour), y: .value("°C", p.value), series: .value("Pièce", "Extérieur"))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Self.sky.opacity(0.9))
                                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5]))
                        }
                    }
                    .chartXScale(domain: 0...23)
                    .chartXAxis { axisHour }
                    .chartYAxis { axisY("°") }
                    .frame(height: 200)
                }
            }
        }
    }

    // MARK: 4. Heures de chauffe dans la journee

    private var heatingHoursCard: some View {
        var heat: [String: (Double, Int)] = [:]
        for s in samples { let k = "\(s.room)|\(hourOf(s.date))"; let c = heat[k] ?? (0, 0); heat[k] = (c.0 + (s.heating ? 1 : 0), c.1 + 1) }
        let pts: [H] = rooms.flatMap { room in
            (0..<24).compactMap { h in heat["\(room)|\(h)"].map { H(hour: h, room: room, value: $0.0 / Double($0.1) * 100) } }
        }
        let any = pts.contains { $0.value > 0 }
        return GlassCard(title: "Quand le chauffage tourne",
                         subtitle: "Part du temps où la pièce chauffe, selon l'heure de la journée (estimée : consigne > mesure + 0,2 °).") {
            if !any {
                EmptyNote(text: "Aucune chauffe sur cette période 🧊")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: roomLegend)
                    Chart(pts) { p in
                        BarMark(x: .value("Heure", p.hour), y: .value("% du temps", p.value))
                            .position(by: .value("Pièce", p.room))
                            .foregroundStyle(roomColor(p.room))
                            .cornerRadius(3)
                    }
                    .chartXScale(domain: -1...24)
                    .chartXAxis { axisHour }
                    .chartYAxis { axisY("%") }
                    .frame(height: 200)
                }
            }
        }
    }

    // MARK: 5. Repartition des modes

    private struct Share: Identifiable {
        let room: String
        let label: String
        let fraction: Double
        var id: String { "\(room)|\(label)" }
    }

    private var modeShareCard: some View {
        let groups = byRoom
        let ranks = ModeStyle.zoneRanks()
        var items: [Share] = []
        var labels: [String] = []
        for room in rooms {
            let rows = groups[room] ?? []
            var secs: [String: Double] = [:]
            for (i, s) in rows.enumerated() {
                secs[ModeStyle.label(s), default: 0] += weight(s, next: i + 1 < rows.count ? rows[i + 1].date : nil)
            }
            let total = secs.values.reduce(0, +)
            guard total > 0 else { continue }
            for (l, v) in secs.sorted(by: { $0.key < $1.key }) {
                items.append(Share(room: room, label: l, fraction: v / total))
                if !labels.contains(l) { labels.append(l) }
            }
        }
        return GlassCard(title: "Répartition des modes",
                         subtitle: "Part du temps passée dans chaque zone du planning ou mode, pièce par pièce.") {
            if items.isEmpty {
                EmptyNote(text: "Pas encore de données")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: labels.map { (ModeStyle.color($0, ranks: ranks), $0) })
                    Chart(items) { it in
                        BarMark(x: .value("Part", it.fraction), y: .value("Pièce", it.room), height: .fixed(26))
                            .foregroundStyle(ModeStyle.color(it.label, ranks: ranks))
                            .cornerRadius(6)
                    }
                    .chartXScale(domain: 0...1)
                    .chartXAxis {
                        AxisMarks(values: [0, 0.25, 0.5, 0.75, 1.0]) { v in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.06))
                            AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d * 100))%").foregroundStyle(.white.opacity(0.5)) } }
                        }
                    }
                    .chartYAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(.white.opacity(0.7)) } }
                    .frame(height: CGFloat(max(rooms.count, 1)) * 42 + 30)
                }
            }
        }
    }

    // MARK: 6. Chauffe selon le froid dehors

    private struct Daily: Identifiable {
        let day: Date
        let room: String
        let hours: Double
        let outdoor: Double?
        var id: String { "\(day.timeIntervalSince1970)|\(room)" }
    }

    /// Heures par jour et par piece ou `predicate` est vrai, avec l'exterieur moyen du jour.
    private func daily(where predicate: (Sample) -> Bool) -> [Daily] {
        let cal = Calendar.current
        let groups = byRoom
        var outByDay: [Date: (Double, Int)] = [:]
        for s in samples { if let o = s.outdoor { let d = cal.startOfDay(for: s.date); let c = outByDay[d] ?? (0, 0); outByDay[d] = (c.0 + o, c.1 + 1) } }
        var out: [Daily] = []
        for room in rooms {
            let rows = groups[room] ?? []
            var secs: [Date: Double] = [:]
            for (i, s) in rows.enumerated() {
                let d = cal.startOfDay(for: s.date)
                secs[d, default: 0] += predicate(s) ? weight(s, next: i + 1 < rows.count ? rows[i + 1].date : nil) : 0
            }
            for (d, v) in secs { out.append(Daily(day: d, room: room, hours: v / 3600, outdoor: outByDay[d].map { $0.0 / Double($0.1) })) }
        }
        return out.sorted { $0.day < $1.day }
    }

    private var heatVsOutdoorCard: some View {
        let pts = daily(where: { $0.heating }).filter { $0.outdoor != nil }
        return GlassCard(title: "Chauffe selon le froid dehors",
                         subtitle: "Un point par jour et par pièce : plus il fait froid dehors (à gauche), plus on s'attend à chauffer longtemps.") {
            if pts.isEmpty {
                EmptyNote(text: "Pas encore de jour complet avec température extérieure 🌤️")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: roomLegend)
                    Chart(pts) { p in
                        PointMark(x: .value("Extérieur moyen", p.outdoor ?? 0), y: .value("Heures de chauffe", p.hours))
                            .symbolSize(130)
                            .foregroundStyle(roomColor(p.room).opacity(0.85))
                    }
                    .chartXAxis {
                        AxisMarks { v in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.06))
                            AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d))°").foregroundStyle(.white.opacity(0.5)) } }
                        }
                    }
                    .chartYAxis { axisY("h") }
                    .frame(height: 200)
                }
            }
        }
    }

    // MARK: 7. Refroidissement

    private struct Rate: Identifiable {
        let room: String
        let perHour: Double
        var id: String { room }
    }

    private var coolingCard: some View {
        let groups = byRoom
        var rates: [Rate] = []
        for room in rooms {
            let rows = groups[room] ?? []
            var sum = 0.0, hours = 0.0
            for (a, b) in zip(rows, rows.dropFirst()) {
                let dt = b.date.timeIntervalSince(a.date)
                guard dt >= 300, dt <= 2400, !a.heating, !b.heating, !a.openWindow,
                      let ma = a.measured, let mb = b.measured else { continue }
                sum += mb - ma; hours += dt / 3600
            }
            if hours > 0.5 { rates.append(Rate(room: room, perHour: sum / hours)) }
        }
        return GlassCard(title: "Refroidissement sans chauffage",
                         subtitle: "Variation moyenne en °C par heure quand le radiateur est coupé : plus c'est négatif, plus la pièce perd vite sa chaleur. Le soleil fausse un peu le résultat.") {
            if rates.isEmpty {
                EmptyNote(text: "Pas assez de relevés sans chauffage")
            } else {
                Chart(rates) { r in
                    BarMark(x: .value("Pièce", r.room), y: .value("°C / h", r.perHour))
                        .foregroundStyle(roomColor(r.room))
                        .cornerRadius(8)
                        .annotation(position: r.perHour < 0 ? .bottom : .top) {
                            Text(String(format: "%+.2f °/h", r.perHour))
                                .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                        }
                }
                .chartYAxis { axisY("°") }
                .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(.white.opacity(0.7)) } }
                .frame(height: 200)
            }
        }
    }

    // MARK: 8. Presence

    private var presenceCard: some View {
        var pres: [String: (Double, Int)] = [:]
        var known = false
        for s in samples {
            guard let p = s.presence else { continue }
            known = true
            let k = "\(s.room)|\(hourOf(s.date))"; let c = pres[k] ?? (0, 0); pres[k] = (c.0 + (p ? 1 : 0), c.1 + 1)
        }
        let pts: [H] = rooms.flatMap { room in
            (0..<24).compactMap { h in pres["\(room)|\(h)"].map { H(hour: h, room: room, value: $0.0 / Double($0.1) * 100) } }
        }
        return GlassCard(title: "Présence détectée",
                         subtitle: "Part du temps où le radiateur détecte quelqu'un dans la pièce, selon l'heure (capteur du radiateur).") {
            if !known {
                EmptyNote(text: "Collecte de la présence en cours : les premiers relevés arrivent 👀")
            } else if !pts.contains(where: { $0.value > 0 }) {
                EmptyNote(text: "Aucune présence détectée sur cette période")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: roomLegend)
                    Chart(pts) { p in
                        BarMark(x: .value("Heure", p.hour), y: .value("% du temps", p.value))
                            .position(by: .value("Pièce", p.room))
                            .foregroundStyle(roomColor(p.room))
                            .cornerRadius(3)
                    }
                    .chartXScale(domain: -1...24)
                    .chartXAxis { axisHour }
                    .chartYAxis { axisY("%") }
                    .frame(height: 200)
                }
            }
        }
    }

    // MARK: 9. Prechauffage

    private var anticipationCard: some View {
        let known = samples.contains { $0.anticipating != nil }
        let pts = daily(where: { $0.anticipating == true })
        return GlassCard(title: "Préchauffage anticipé",
                         subtitle: "Temps passé par jour à chauffer en avance pour atteindre la consigne à l'heure prévue par le planning.") {
            if !known {
                EmptyNote(text: "Collecte de l'anticipation en cours : les premiers relevés arrivent ⏱️")
            } else if !pts.contains(where: { $0.hours > 0 }) {
                EmptyNote(text: "Aucun préchauffage sur cette période")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Legend(items: roomLegend)
                    Chart(pts) { d in
                        BarMark(x: .value("Jour", d.day, unit: .day), y: .value("Heures", d.hours))
                            .foregroundStyle(roomColor(d.room)).cornerRadius(6)
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.abbreviated).day()).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    .chartYAxis { axisY("h") }
                    .frame(height: 180)
                }
            }
        }
    }

    // MARK: 10. Wi-Fi de la passerelle

    private var wifiCard: some View {
        var seen = Set<Date>()
        var pts: [P] = []
        var chunk = 0
        var prev: Date?
        for s in samples {
            guard let w = s.wifi, seen.insert(s.date).inserted else { continue }
            if let p = prev, s.date.timeIntervalSince(p) > Self.lineGap { chunk += 1 }
            prev = s.date
            pts.append(P(date: s.date, room: "Wi-Fi", value: Double(w), series: "w-\(chunk)"))
        }
        pts = thin(pts)
        let accent = hex(0xB6FF3B)
        return GlassCard(title: "Wi-Fi de la passerelle",
                         subtitle: "Force du signal Wi-Fi de la passerelle Intuis (plus haut = meilleur).") {
            if pts.isEmpty {
                EmptyNote(text: "Collecte du Wi-Fi en cours : les premiers relevés arrivent 📶")
            } else {
                Chart(pts) { p in
                    LineMark(x: .value("Heure", p.date), y: .value("Signal", p.value), series: .value("s", p.series))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .shadow(color: accent.opacity(0.6), radius: 4)
                }
                .chartXScale(domain: domain)
                .chartXAxis { axisX }
                .chartYAxis { axisY("") }
                .frame(height: 160)
            }
        }
    }
}
