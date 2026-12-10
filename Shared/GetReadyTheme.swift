import SwiftUI
import UIKit

enum GetReadyTheme {
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let small: CGFloat = 12
        static let medium: CGFloat = 18
        static let large: CGFloat = 26
    }

    static let background = adaptive(
        light: rgb(1.00, 0.98, 0.94),
        dark: rgb(0.10, 0.075, 0.07)
    )
    static let backgroundAccent = adaptive(
        light: rgb(1.00, 0.88, 0.72),
        dark: rgb(0.23, 0.13, 0.10)
    )
    static let surface = adaptive(
        light: rgb(1.00, 0.995, 0.98),
        dark: rgb(0.15, 0.11, 0.10)
    )
    static let surfaceElevated = adaptive(
        light: rgb(1.00, 1.00, 1.00),
        dark: rgb(0.20, 0.145, 0.13)
    )
    static let textPrimary = adaptive(
        light: rgb(0.20, 0.12, 0.08),
        dark: rgb(1.00, 0.96, 0.90)
    )
    static let ink = Color(red: 0.20, green: 0.12, blue: 0.08)
    static let textSecondary = adaptive(
        light: rgb(0.43, 0.36, 0.32),
        dark: rgb(0.78, 0.69, 0.63)
    )
    static let border = adaptive(
        light: rgb(0.91, 0.85, 0.78),
        dark: rgb(0.34, 0.25, 0.22)
    )

    static let coral = Color(red: 1.00, green: 0.47, blue: 0.34)
    static let coralDeep = Color(red: 0.94, green: 0.31, blue: 0.28)
    static let apricot = Color(red: 1.00, green: 0.79, blue: 0.43)
    static let orange = Color(red: 1.00, green: 0.59, blue: 0.18)
    static let cobalt = Color(red: 0.25, green: 0.36, blue: 0.90)
    static let cobaltDeep = Color(red: 0.18, green: 0.25, blue: 0.72)
    static let berry = Color(red: 0.65, green: 0.29, blue: 0.79)
    static let berryDeep = Color(red: 0.49, green: 0.16, blue: 0.68)
    static let mint = Color(red: 0.34, green: 0.79, blue: 0.65)
    static let mintDeep = Color(red: 0.15, green: 0.62, blue: 0.49)
    static let destructive = Color(red: 0.84, green: 0.20, blue: 0.22)

    static let primaryGradient = LinearGradient(
        colors: [berry, berryDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let sunriseGradient = LinearGradient(
        colors: [
            Color(red: 1.00, green: 0.58, blue: 0.43),
            Color(red: 1.00, green: 0.78, blue: 0.45),
            Color(red: 1.00, green: 0.91, blue: 0.72),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    private static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1)
    }

    static func color(fromHex hex: String?) -> Color? {
        guard let hex else { return nil }
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}
