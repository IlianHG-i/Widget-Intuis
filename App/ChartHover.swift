import SwiftUI
import Charts

/// Un point a afficher sous la souris (x : date du releve, y : valeur ou categorie de l'axe vertical).
struct HoverDot {
    var x: Date? = nil          // nil = meme x que la ligne verticale
    var y: Double? = nil
    var category: String? = nil
    var color: Color
}

/// Contenu de la bulle et des points pour une date survolee.
struct HoverInfo {
    var x: Date
    var title: String
    var lines: [(Color, String)]
    var dots: [HoverDot]
}

/// Indice du releve le plus proche de `date` dans un tableau trie par date (recherche dichotomique),
/// nil si plus loin que `maxGap`.
func nearestIndex<T>(_ a: [T], to date: Date, maxGap: TimeInterval = 3600, key: (T) -> Date) -> Int? {
    guard !a.isEmpty else { return nil }
    var lo = 0
    var hi = a.count - 1
    while lo < hi {
        let mid = (lo + hi) / 2
        if key(a[mid]) < date { lo = mid + 1 } else { hi = mid }
    }
    var best = lo
    if lo > 0 {
        let before = abs(key(a[lo - 1]).timeIntervalSince(date))
        let after = abs(key(a[lo]).timeIntervalSince(date))
        if before <= after { best = lo - 1 }
    }
    return abs(key(a[best]).timeIntervalSince(date)) <= maxGap ? best : nil
}

/// Calque de survol pose PAR-DESSUS un graphe (`.chartOverlay`) : le graphe lui-meme ne change pas quand la souris bouge,
/// seul ce calque est redessine (trait vertical, points, bulle). C'est ce qui evite le lag.
struct ChartHoverOverlay: View {
    let proxy: ChartProxy
    let lookup: (Date) -> HoverInfo?
    @State private var hovered: Date?

    var body: some View {
        GeometryReader { geo in
            let plot: CGRect = plotRect(geo)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in update(phase, plot: plot) }
                if let d = hovered, let info = lookup(d) {
                    HoverLayer(proxy: proxy, info: info, plot: plot, size: geo.size)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func plotRect(_ geo: GeometryProxy) -> CGRect {
        guard let anchor = proxy.plotFrame else { return .zero }
        return geo[anchor]
    }

    private func update(_ phase: HoverPhase, plot: CGRect) {
        switch phase {
        case .active(let p):
            let x = p.x - plot.minX
            if x >= 0, x <= plot.width {
                hovered = proxy.value(atX: x, as: Date.self)
            } else {
                hovered = nil
            }
        case .ended:
            hovered = nil
        }
    }
}

/// Trait vertical, points et bulle (dessines uniquement pendant le survol).
private struct HoverLayer: View {
    let proxy: ChartProxy
    let info: HoverInfo
    let plot: CGRect
    let size: CGSize

    var body: some View {
        let px: CGFloat = plot.minX + (proxy.position(forX: info.x) ?? 0)
        ZStack(alignment: .topLeading) {
            Path { p in
                p.move(to: CGPoint(x: px, y: plot.minY))
                p.addLine(to: CGPoint(x: px, y: plot.maxY))
            }
            .stroke(Color.white.opacity(0.3), lineWidth: 1)

            ForEach(info.dots.indices, id: \.self) { i in
                dotView(info.dots[i])
            }

            TipBox(title: info.title, lines: info.lines)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: px > plot.midX ? .topLeading : .topTrailing)
                .padding(.leading, plot.minX + 8)
                .padding(.trailing, size.width - plot.maxX + 8)
                .padding(.top, plot.minY + 4)
        }
    }

    @ViewBuilder
    private func dotView(_ dot: HoverDot) -> some View {
        if let pos = position(of: dot) {
            ZStack {
                Circle().fill(dot.color.opacity(0.3)).frame(width: 16, height: 16)
                Circle().fill(Color.white).frame(width: 7, height: 7)
            }
            .position(pos)
        }
    }

    private func position(of dot: HoverDot) -> CGPoint? {
        guard let x = proxy.position(forX: dot.x ?? info.x) else { return nil }
        var y: CGFloat?
        if let v = dot.y {
            y = proxy.position(forY: v)
        } else if let c = dot.category {
            y = proxy.position(forY: c)
        }
        guard let yy = y else { return nil }
        return CGPoint(x: plot.minX + x, y: plot.minY + yy)
    }
}
