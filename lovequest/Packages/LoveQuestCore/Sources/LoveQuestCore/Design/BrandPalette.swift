import Foundation

/// Brand colours from the spec, plus the WCAG maths used to verify text/background pairs.
/// The SwiftUI layer reads these hex values, so the contrast tests cover what ships.
public struct RGBColor: Equatable, Sendable {
    public let red: Double, green: Double, blue: Double

    public init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    /// WCAG 2.x relative luminance.
    public var relativeLuminance: Double {
        func channel(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    public func contrastRatio(with other: RGBColor) -> Double {
        let a = relativeLuminance, b = other.relativeLuminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

public enum BrandPalette {
    public static let burgundy: UInt32 = 0x581C35
    public static let rose: UInt32 = 0xE88DA5
    public static let gold: UInt32 = 0xD4AF77
    public static let cream: UInt32 = 0xFFF5F0
    public static let midnight: UInt32 = 0x25152E

    /// Text/background pairs the app actually uses, with the minimum ratio each must meet.
    /// 4.5 = WCAG AA body text; 3.0 = large text (≥ 18 pt bold / 24 pt) and essential UI shapes.
    public struct Pairing: Sendable {
        public let name: String
        public let foreground: UInt32
        public let background: UInt32
        public let minimumRatio: Double
    }

    public static let pairings: [Pairing] = [
        Pairing(name: "Light: body text on background", foreground: burgundy, background: cream, minimumRatio: 4.5),
        Pairing(name: "Light: secondary text on background", foreground: midnight, background: cream, minimumRatio: 4.5),
        Pairing(name: "Light: primary button label", foreground: cream, background: burgundy, minimumRatio: 4.5),
        Pairing(name: "Light: text on rose card", foreground: midnight, background: rose, minimumRatio: 4.5),
        Pairing(name: "Light: text on gold badge", foreground: midnight, background: gold, minimumRatio: 4.5),
        Pairing(name: "Dark: body text on background", foreground: cream, background: midnight, minimumRatio: 4.5),
        Pairing(name: "Dark: accent text on background", foreground: rose, background: midnight, minimumRatio: 4.5),
        Pairing(name: "Dark: gold text on background", foreground: gold, background: midnight, minimumRatio: 4.5),
        Pairing(name: "Dark: primary button label", foreground: midnight, background: rose, minimumRatio: 4.5),
        Pairing(name: "Dark: body text on card", foreground: cream, background: burgundy, minimumRatio: 4.5),
    ]

    /// Combinations that FAIL body-text contrast and must only be used decoratively or for large text.
    public static let decorativeOnly: [(UInt32, UInt32)] = [
        (rose, cream), (gold, cream), (burgundy, midnight),
    ]
}
