import SwiftUI

enum Theme {
    /// Palettes froid (bas) -> chaud (haut), repartie de 10 a 25 deg.
    static let paletteNames = ["Vif", "Néon", "Blanc chaud", "Sunset"]
    private static let palettes: [[UInt32]] = [
        [0x0A5CFF, 0x00B7FF, 0xFFE100, 0xFF8A00, 0xFF2D1F],             // bleu -> cyan -> JAUNE -> orange -> rouge
        [0x1E3CFF, 0x00C8FF, 0x30E070, 0xFFE100, 0xFF8A00, 0xFF1F1F],   // + vert : carte thermique saturee
        [0x1E6BFF, 0x6FC4FF, 0xFFF1C2, 0xFFB000, 0xFF6A00, 0xFF2D1F],   // bleu -> creme -> ambre -> rouge
        [0x2A52FF, 0x8A3DFF, 0xFF2E93, 0xFF6A00, 0xFF1F1F],             // bleu -> violet -> rose -> rouge
    ]

    static var paletteIndex: Int {
        // Neon (1) par defaut tant que rien n'est choisi
        let v = (UserDefaults.standard.object(forKey: "palette") as? Int) ?? 1
        return min(max(v, 0), palettes.count - 1)
    }

    private static func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    static func color(for temp: Double) -> Color {
        let stops = palettes[paletteIndex]
        let pos = min(max((temp - 10) / 15, 0), 1) * Double(stops.count - 1)
        let i = min(Int(pos), stops.count - 2)
        let f = pos - Double(i)
        let (r1, g1, b1) = rgb(stops[i]), (r2, g2, b2) = rgb(stops[i + 1])
        return Color(red: r1 + (r2 - r1) * f, green: g1 + (g2 - g1) * f, blue: b1 + (b2 - b1) * f)
    }

    static let background = LinearGradient(
        colors: [Color(red: 0.08, green: 0.09, blue: 0.13), Color(red: 0.04, green: 0.04, blue: 0.07)],
        startPoint: .top, endPoint: .bottom)
}
