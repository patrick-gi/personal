// swift-tools-version:5.10
// LoveQuestCore holds everything that does not depend on UIKit/SwiftUI/StoreKit:
// content models, bundled content, game engine, entitlement policy and journey logic.
// It builds and tests on macOS, iOS and Linux (`swift test`).
import PackageDescription

let package = Package(
    name: "LoveQuestCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14), .macCatalyst(.v17)],
    products: [
        .library(name: "LoveQuestCore", targets: ["LoveQuestCore"])
    ],
    targets: [
        .target(
            name: "LoveQuestCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "LoveQuestCoreTests",
            dependencies: ["LoveQuestCore"]
        )
    ]
)
