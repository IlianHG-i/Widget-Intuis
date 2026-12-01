import Foundation

func fmt(_ t: Double?) -> String {
    guard let t else { return "–" }
    return t.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f°", t) : String(format: "%.1f°", t)
}
