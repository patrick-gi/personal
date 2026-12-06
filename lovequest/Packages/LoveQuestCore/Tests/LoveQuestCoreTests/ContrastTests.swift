import XCTest
@testable import LoveQuestCore

final class ContrastTests: XCTestCase {
    func testKnownRatios() {
        XCTAssertEqual(RGBColor(hex: 0x000000).contrastRatio(with: RGBColor(hex: 0xFFFFFF)), 21, accuracy: 0.01)
        XCTAssertEqual(RGBColor(hex: 0x777777).contrastRatio(with: RGBColor(hex: 0xFFFFFF)), 4.48, accuracy: 0.01)
    }

    func testShippedPairingsMeetWCAG() {
        for p in BrandPalette.pairings {
            let ratio = RGBColor(hex: p.foreground).contrastRatio(with: RGBColor(hex: p.background))
            XCTAssertGreaterThanOrEqual(ratio, p.minimumRatio, "\(p.name): \(String(format: "%.2f", ratio))")
        }
    }

    func testDecorativePairsReallyFailBodyText() {
        for (fg, bg) in BrandPalette.decorativeOnly {
            XCTAssertLessThan(RGBColor(hex: fg).contrastRatio(with: RGBColor(hex: bg)), 4.5)
        }
    }
}
