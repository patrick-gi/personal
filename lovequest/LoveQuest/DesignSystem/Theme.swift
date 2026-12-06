import SwiftUI
import UIKit
import LoveQuestCore

extension Color {
    init(hex: UInt32) {
        let c = RGBColor(hex: hex)
        self.init(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: 1)
    }

    /// A colour that switches between light and dark appearance.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            let c = RGBColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
            return UIColor(red: c.red, green: c.green, blue: c.blue, alpha: 1)
        })
    }
}

/// Semantic colours. Every text/background pair used here is listed in `BrandPalette.pairings`
/// and covered by ContrastTests in LoveQuestCore.
enum Theme {
    static let background = Color.adaptive(light: BrandPalette.cream, dark: BrandPalette.midnight)
    static let card = Color.adaptive(light: 0xFFFFFF, dark: BrandPalette.burgundy)
    static let primaryText = Color.adaptive(light: BrandPalette.burgundy, dark: BrandPalette.cream)
    static let secondaryText = Color.adaptive(light: BrandPalette.midnight, dark: BrandPalette.cream)
    static let accent = Color.adaptive(light: BrandPalette.burgundy, dark: BrandPalette.rose)
    static let accentLabel = Color.adaptive(light: BrandPalette.cream, dark: BrandPalette.midnight)
    static let highlight = Color.adaptive(light: BrandPalette.burgundy, dark: BrandPalette.gold)
    /// Decorative only (gradients, borders, large shapes). Never body text on cream.
    static let rose = Color(hex: BrandPalette.rose)
    static let gold = Color(hex: BrandPalette.gold)
    static let burgundy = Color(hex: BrandPalette.burgundy)
    static let midnight = Color(hex: BrandPalette.midnight)

    static let heroGradient = LinearGradient(colors: [Color(hex: BrandPalette.burgundy), Color(hex: BrandPalette.midnight)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)
    static let minimumTapTarget: CGFloat = 44
}

/// Elegant serif display type that scales with Dynamic Type.
extension Font {
    static let displayTitle = Font.system(.largeTitle, design: .serif).weight(.semibold)
    static let cardTitle = Font.system(.title2, design: .serif).weight(.medium)
    static let sectionTitle = Font.system(.title3, design: .serif).weight(.semibold)
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.accentLabel)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal)
            .background(Theme.accent.opacity(isEnabled ? 1 : 0.4), in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
            .contentShape(Capsule())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.primaryText)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal)
            .overlay(Capsule().strokeBorder(Theme.accent, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var lqPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var lqSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// Rounded card container used for prompts and tiles.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.rose.opacity(0.5), lineWidth: 1))
            .shadow(color: Theme.midnight.opacity(0.12), radius: 12, y: 6)
    }
}

extension View {
    func lqCard() -> some View { modifier(CardBackground()) }

    /// Full-screen brand background.
    func lqScreenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }
}

/// Subtle entrance animation for prompt cards that respects Reduce Motion.
struct CardEntrance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: String

    func body(content: Content) -> some View {
        content
            .id(id)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                               removal: .move(edge: .leading).combined(with: .opacity)))
    }
}
