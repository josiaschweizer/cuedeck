import SwiftUI

extension Color {
    /// "#RRGGBB" or "#RRGGBBAA".
    nonisolated init?(hex: String) {
        let digits = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        let hasAlpha = digits.count == 8
        let rgb = hasAlpha ? value >> 8 : value
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            opacity: hasAlpha ? Double(value & 0xFF) / 255 : 1)
    }

    /// "#RRGGBB" in sRGB, as stored in the presentation; opacity is dropped.
    var hexString: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .white
        let channels = [color.redComponent, color.greenComponent, color.blueComponent].map { min(max($0, 0), 1) }
        return "#" + channels.map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
    }
}
