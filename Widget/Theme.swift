import SwiftUI

enum Theme {
    /// Echelle : bleu (froid) -> orange -> rouge (chaud)
    private static let stops: [(t: Double, r: Double, g: Double, b: Double)] = [
        (7,  0.20, 0.45, 1.00),
        (13, 0.25, 0.70, 1.00),
        (17, 1.00, 0.78, 0.25),
        (20, 1.00, 0.60, 0.10),
        (23, 1.00, 0.38, 0.12),
        (28, 1.00, 0.18, 0.18),
    ]

    static func color(for temp: Double) -> Color {
        if temp <= stops.first!.t { let s = stops.first!; return Color(red: s.r, green: s.g, blue: s.b) }
        if temp >= stops.last!.t { let s = stops.last!; return Color(red: s.r, green: s.g, blue: s.b) }
        for i in 1..<stops.count where temp <= stops[i].t {
            let a = stops[i - 1], b = stops[i]
            let f = (temp - a.t) / (b.t - a.t)
            return Color(red: a.r + (b.r - a.r) * f, green: a.g + (b.g - a.g) * f, blue: a.b + (b.b - a.b) * f)
        }
        return .white
    }

    static let background = LinearGradient(
        colors: [Color(red: 0.08, green: 0.09, blue: 0.13), Color(red: 0.04, green: 0.04, blue: 0.07)],
        startPoint: .top, endPoint: .bottom)
}
