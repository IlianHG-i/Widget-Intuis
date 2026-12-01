import SwiftUI

enum Theme {
    /// Palettes froid (bas) -> chaud (haut), repartie de 10 a 25 deg.
    static let paletteNames = ["Blanc chaud", "Coucher de soleil", "Thermique", "Bleu & corail"]
    private static let palettes: [[UInt32]] = [
        [0x3A7BFF, 0x8CC4FF, 0xF4F1EC, 0xFFB36B, 0xFF7A2F, 0xFF3B30],   // bleu -> blanc -> orange -> rouge
        [0x3B6BFF, 0x7B5CFF, 0xC455D6, 0xFF5E8A, 0xFF7A3D, 0xFF3B30],   // bleu -> violet -> rose -> rouge
        [0x2F5BFF, 0x19B5FF, 0x3DDC97, 0xF5D90A, 0xFF8A1F, 0xFF3B30],   // carte thermique classique
        [0x2F6BFF, 0x58A0FF, 0xFF9F5A, 0xFF6A1F, 0xFF2D2D],             // bleu vif -> corail -> rouge
    ]

    static var paletteIndex: Int {
        min(max(UserDefaults.standard.integer(forKey: "palette"), 0), palettes.count - 1)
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
