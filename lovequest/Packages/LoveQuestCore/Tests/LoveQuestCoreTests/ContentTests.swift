import XCTest
@testable import LoveQuestCore

final class ContentTests: XCTestCase {
    var library: ContentLibrary!

    override func setUpWithError() throws {
        library = try ContentLibrary.bundled()
    }

    func testBundledContentPassesValidation() {
        let issues = ContentValidator.validate(library)
        XCTAssertEqual(issues, [], issues.map(\.description).joined(separator: "\n"))
    }

    func testAtLeast500UniqueItems() {
        XCTAssertGreaterThanOrEqual(library.items.count, 500)
        XCTAssertEqual(Set(library.items.map(\.id)).count, library.items.count)
        XCTAssertEqual(Set(library.items.map { $0.text.lowercased() }).count, library.items.count)
    }

    func testFiftyItemsPerGame() {
        for game in GameID.allCases {
            XCTAssertGreaterThanOrEqual(library.items(for: game).count, 50, game.rawValue)
        }
    }

    func testThirtyDistinctDailyActivities() {
        let days = library.dailyActivities
        XCTAssertEqual(days.compactMap(\.dayNumber), Array(1...30))
        XCTAssertEqual(Set(days.map(\.text)).count, 30)
    }

    func testCatalogCoversEveryGame() {
        XCTAssertEqual(Set(GameCatalog.all.map(\.id)), Set(GameID.allCases))
        XCTAssertEqual(GameCatalog.all.count, 10)
    }

    func testIDsAreStableFormat() {
        for item in library.items {
            XCTAssertNotNil(item.id.range(of: #"^[a-z0-9]+-\d{3}$"#, options: .regularExpression), item.id)
        }
    }

    func testEveryGameHasMeaningfulFreeSample() {
        for game in GameID.allCases {
            let free = library.items(for: game).filter { $0.entitlement == .free }
            XCTAssertGreaterThanOrEqual(free.count, 10, game.rawValue)
        }
        let freeTruths = library.items(for: .truthOrDare).filter { $0.entitlement == .free && $0.category == "truth" }
        let freeDares = library.items(for: .truthOrDare).filter { $0.entitlement == .free && $0.category == "dare" }
        XCTAssertFalse(freeTruths.isEmpty)
        XCTAssertFalse(freeDares.isEmpty)
    }

    func testRouletteCategoriesMatchFilterLabels() {
        let categories = Set(library.items(for: .dateNightRoulette).map(\.category))
        XCTAssertEqual(categories, Set(DateIdeaCategory.allCases.map(\.rawValue)))
    }

    func testValidatorCatchesProblems() {
        let a = ContentItem(id: "x-001", gameId: .reigniteSpark, category: "c", comfortLevel: .gentle, goals: [.fun],
                            durationMinutes: 3, text: "If you really loved me you would do this.", instructions: "i", entitlement: .free)
        let dup = ContentItem(id: "x-001", gameId: .reigniteSpark, category: "c", comfortLevel: .gentle, goals: [],
                              durationMinutes: 0, text: "If you really loved me you would do this.", instructions: "", entitlement: .free)
        let messages = ContentValidator.validate(ContentLibrary(items: [a, dup])).map(\.message)
        XCTAssertTrue(messages.contains("duplicate id"))
        XCTAssertTrue(messages.contains("duplicate text"))
        XCTAssertTrue(messages.contains("missing instructions"))
        XCTAssertTrue(messages.contains("missing relationship goals"))
        XCTAssertTrue(messages.contains("duration out of range"))
        XCTAssertTrue(messages.contains { $0.contains("disallowed term") })
        XCTAssertTrue(messages.contains { $0.contains("expected at least 500") })
    }

    func testRejectsUnsupportedSchema() {
        let data = Data(#"{"schemaVersion": 99, "items": []}"#.utf8)
        XCTAssertThrowsError(try ContentLibrary.decode(data)) { error in
            XCTAssertEqual(error as? ContentError, .unsupportedSchema(99))
        }
    }

    func testFeaturedGameRotatesAndSkipsThirtyDays() {
        var seen = Set<GameID>()
        var date = Date(timeIntervalSince1970: 1_700_000_000)
        for _ in 0..<9 {
            seen.insert(library.featuredGame(on: date))
            date.addTimeInterval(86_400)
        }
        XCTAssertEqual(seen.count, 9)
        XCTAssertFalse(seen.contains(.thirtyDays))
    }
}

final class ValidatorWordMatchTests: XCTestCase {
    func testWholeWordMatching() {
        XCTAssertFalse(ContentValidator.containsWord("loser", in: "We feel closer now."))
        XCTAssertTrue(ContentValidator.containsWord("loser", in: "Don't be a Loser."))
        XCTAssertTrue(ContentValidator.containsWord("you must", in: "You must do it."))
    }
}
