import SwiftUI
import Charts

// MARK: - Donnees d'un graphe empile

private struct EnergySlice {
    let label: String
    let color: Color
    let kwh: Double
}

private struct EnergyBar {
    let start: Date
    let end: Date
    let slices: [EnergySlice]

    var total: Double { slices.reduce(0) { $0 + $1.kwh } }
    var duration: TimeInterval { end.timeIntervalSince(start) }
    var center: Date { start.addingTimeInterval(duration / 2) }
}

/// Un rectangle du graphe : une pièce (ou un tarif) sur une tranche, empilé au-dessus des précédents.
private struct EnergySegment: Identifiable {
    let start: Date
    let end: Date
    let y0: Double
    let y1: Double
    let color: Color
    let label: String
    var id: String { "\(start.timeIntervalSince1970)|\(label)" }
}

private func kwhText(_ v: Double) -> String { String(format: v < 10 ? "%.2f kWh" : "%.1f kWh", v) }

// MARK: - Cartes de consommation

/// Consommation électrique des radiateurs, telle que l'app Intuis l'affiche (compteur du serveur, pas une estimation).
struct EnergyCards: View {
    let buckets: [EnergyBucket]
    let failure: String?
    let period: StatsView.Period
    let rooms: [String]
    let roomColor: (String) -> Color

    private static let peakColor = hex(0xFF8A00)
    private static let offPeakColor = hex(0x4D7CFF)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            consumptionCard
            if buckets.contains(where: { $0.offPeakWh > 0 }) { tariffCard }
        }
    }

    // MARK: Calculs

    private var starts: [Date: [EnergyBucket]] { Dictionary(grouping: buckets, by: \.start) }

    private func bars(_ slices: ([EnergyBucket]) -> [EnergySlice]) -> [EnergyBar] {
        let groups = starts
        return groups.keys.sorted().compactMap { s in
            guard let items = groups[s], let first = items.first else { return nil }
            return EnergyBar(start: s, end: first.end, slices: slices(items))
        }
    }

    private var totalKWh: Double { buckets.reduce(0) { $0 + $1.totalWh } / 1000 }

    private func roomKWh(_ room: String) -> Double {
        buckets.filter { $0.room == room }.reduce(0) { $0 + $1.totalWh } / 1000
    }

    private var todayKWh: Double {
        let midnight = Calendar.current.startOfDay(for: Date())
        return buckets.filter { $0.start >= midnight }.reduce(0) { $0 + $1.totalWh } / 1000
    }

    private var dayCount: Int {
        Set(buckets.map { Calendar.current.startOfDay(for: $0.start) }).count
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, minHeight: 90)
    }

    // MARK: Consommation par pièce

    private var consumptionCard: some View {
        let roomBars = bars { items in
            rooms.compactMap { room in
                items.first { $0.room == room }.map { EnergySlice(label: room, color: roomColor(room), kwh: $0.totalWh / 1000) }
            }
        }
        return GlassCard(title: "Consommation",
                         subtitle: "Énergie électrique des radiateurs en kWh, empilée par pièce (mêmes valeurs que l'app Intuis).") {
            if buckets.isEmpty {
                empty(failure.map { "Consommation indisponible : \($0)" } ?? "Chargement de la consommation…")
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    summary
                    Legend(items: rooms.map { (roomColor($0), "\($0) · \(kwhText(roomKWh($0)))") })
                    EnergyChart(bars: roomBars, period: period, height: 240)
                }
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 10) {
            tile("Total", kwhText(totalKWh), period == .hour ? "1 dernière heure" : "sur la période")
            if period != .hour { tile("Aujourd'hui", kwhText(todayKWh), "depuis minuit") }
            if (period == .week || period == .month), dayCount > 0 {
                tile("Moyenne", kwhText(totalKWh / Double(dayCount)), "par jour")
            }
        }
    }

    private func tile(_ title: String, _ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.system(size: 22, weight: .heavy, design: .rounded))
            Text(caption).font(.system(size: 10, design: .rounded)).foregroundStyle(.white.opacity(0.45))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    // MARK: Heures pleines / creuses

    private var tariffCard: some View {
        let peak = buckets.reduce(0) { $0 + $1.peakWh } / 1000
        let off = buckets.reduce(0) { $0 + $1.offPeakWh } / 1000
        let all = max(peak + off, 0.0001)
        let tariffBars = bars { items in
            [EnergySlice(label: "Heures pleines", color: Self.peakColor, kwh: items.reduce(0) { $0 + $1.peakWh } / 1000),
             EnergySlice(label: "Heures creuses", color: Self.offPeakColor, kwh: items.reduce(0) { $0 + $1.offPeakWh } / 1000)]
        }
        return GlassCard(title: "Heures pleines / creuses",
                         subtitle: "Part de la consommation faite aux heures creuses (environ 23h30 à 7h30) : plus elle est haute, moins ça coûte.") {
            VStack(alignment: .leading, spacing: 10) {
                Legend(items: [(Self.peakColor, "Heures pleines · \(kwhText(peak)) (\(Int((peak / all * 100).rounded())) %)"),
                               (Self.offPeakColor, "Heures creuses · \(kwhText(off)) (\(Int((off / all * 100).rounded())) %)")])
                EnergyChart(bars: tariffBars, period: period, height: 200)
            }
        }
    }
}

// MARK: - Graphe empilé avec survol

private struct EnergyChart: View {
    let bars: [EnergyBar]
    let period: StatsView.Period
    let height: CGFloat

    private var xFormat: Date.FormatStyle {
        (period == .hour || period == .day) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).day()
    }

    /// Empile les tranches : chaque rectangle part du sommet du précédent.
    private var segments: [EnergySegment] {
        var out: [EnergySegment] = []
        for bar in bars {
            let inset = max(bar.duration * 0.06, 20)
            var base = 0.0
            for s in bar.slices where s.kwh > 0 {
                out.append(EnergySegment(start: bar.start.addingTimeInterval(inset), end: bar.end.addingTimeInterval(-inset),
                                         y0: base, y1: base + s.kwh, color: s.color, label: s.label))
                base += s.kwh
            }
        }
        return out
    }

    private func title(_ bar: EnergyBar) -> String {
        if bar.duration >= 86_400 { return bar.start.formatted(.dateTime.weekday(.wide).day().month()) }
        let day = bar.start.formatted(.dateTime.weekday(.abbreviated).day())
        return "\(day) · \(bar.start.formatted(.dateTime.hour().minute()))–\(bar.end.formatted(.dateTime.hour().minute()))"
    }

    private func makeLookup(step: TimeInterval) -> (Date) -> HoverInfo? {
        let bars = self.bars
        return { date in
            guard let i = nearestIndex(bars, to: date, maxGap: step, key: { (b: EnergyBar) -> Date in b.center }) else { return nil }
            let bar = bars[i]
            var lines: [(Color, String)] = []
            for slice in bar.slices where slice.kwh > 0 {
                lines.append((slice.color, "\(slice.label)  \(kwhText(slice.kwh))"))
            }
            if bar.slices.count > 1 || lines.isEmpty { lines.append((Color.white, "Total  \(kwhText(bar.total))")) }
            return HoverInfo(x: bar.center, title: title(bar), lines: lines,
                             dots: [HoverDot(y: bar.total, color: .white)])
        }
    }

    private var xAxis: some AxisContent {
        AxisMarks(values: .automatic(desiredCount: 6)) { _ in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.06))
            AxisValueLabel(format: xFormat).foregroundStyle(.white.opacity(0.5))
        }
    }

    private var yAxis: some AxisContent {
        AxisMarks(position: .leading) { v in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.white.opacity(0.08))
            AxisValueLabel {
                if let d = v.as(Double.self) { Text(String(format: "%.1f", d)).foregroundStyle(.white.opacity(0.5)) }
            }
        }
    }

    private func chart(from start: Date, to end: Date, step: TimeInterval) -> some View {
        let top = max(bars.map(\.total).max() ?? 0, 0.05) * 1.12
        let lookup = makeLookup(step: step)
        return Chart(segments) { s in
            RectangleMark(xStart: .value("Début", s.start), xEnd: .value("Fin", s.end),
                          yStart: .value("kWh", s.y0), yEnd: .value("kWh", s.y1))
                .foregroundStyle(s.color)
                .cornerRadius(2)
        }
        .chartXScale(domain: start...end)
        .chartYScale(domain: 0...top)
        .chartXAxis { xAxis }
        .chartYAxis { yAxis }
        .chartOverlay { proxy in ChartHoverOverlay(proxy: proxy, lookup: lookup) }
        .frame(height: height)
    }

    var body: some View {
        if let first = bars.first, let last = bars.last {
            chart(from: first.start, to: last.end, step: first.duration)
        }
    }
}
