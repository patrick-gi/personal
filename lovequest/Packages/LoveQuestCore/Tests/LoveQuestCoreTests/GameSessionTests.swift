import XCTest
@testable import LoveQuestCore

final class GameSessionTests: XCTestCase {
    var library: ContentLibrary!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        library = try ContentLibrary.bundled()
    }

    func session(_ game: GameID, policy: EntitlementPolicy = .freeOnly, filter: DeckFilter = DeckFilter(maxComfort: .bold),
                 seed: UInt64 = 42) -> GameSession {
        GameSession(config: SessionConfig(gameID: game, nicknames: ["Ana", ""], durationMinutes: 5, filter: filter, seed: seed),
                    library: library, policy: policy)
    }

    // MARK: Start, next, skip, pause, exit for every game

    func testEveryGameSupportsStartNextSkipPauseExit() {
        for game in GameID.allCases {
            var s = session(game, policy: EntitlementPolicy(ownedProducts: [.lifetime]))
            XCTAssertTrue(s.send(.begin, at: t0), "\(game) begin")
            // Reach a visible card for each mechanic.
            switch s.definition.mechanic {
            case .turnPrompts:
                XCTAssertTrue(s.send(.confirmHandoff, at: t0))
            case .truthOrDare:
                XCTAssertTrue(s.send(.confirmHandoff, at: t0))
                XCTAssertTrue(s.send(.choose(.truth), at: t0))
            case .prediction:
                XCTAssertTrue(s.send(.confirmHandoff, at: t0))
            case .roulette:
                XCTAssertTrue(s.send(.spin, at: t0))
            case .daily:
                break
            }
            XCTAssertNotNil(s.currentItem, "\(game) has a card")
            XCTAssertTrue(s.send(.skip, at: t0), "\(game) skip")
            XCTAssertEqual(s.skippedItemIDs.count, 1, "\(game)")
            XCTAssertTrue(s.send(.pause, at: t0), "\(game) pause")
            XCTAssertTrue(s.isPaused)
            XCTAssertFalse(s.send(.complete, at: t0), "\(game) ignores input while paused")
            XCTAssertTrue(s.send(.resume, at: t0), "\(game) resume")
            XCTAssertTrue(s.send(.end, at: t0), "\(game) exit")
            XCTAssertEqual(s.phase, .finished)
            XCTAssertFalse(s.send(.begin, at: t0))
        }
    }

    func testTurnPromptsAlternatePlayersWithHandoff() {
        var s = session(.reigniteSpark)
        s.send(.begin, at: t0)
        XCTAssertEqual(s.phase, .handoff(to: 0))
        s.send(.confirmHandoff, at: t0)
        guard case .card(_, let p) = s.phase else { return XCTFail("expected card") }
        XCTAssertEqual(p, 0)
        s.send(.complete, at: t0)
        XCTAssertEqual(s.phase, .handoff(to: 1))
        XCTAssertEqual(s.completedItemIDs.count, 1)
    }

    func testFreePolicyOnlyDealsFreeCardsAndRespectsComfort() {
        var s = session(.reigniteSpark, filter: DeckFilter(maxComfort: .gentle))
        for id in s.deck.remaining {
            let item = library.item(id: id)!
            XCTAssertEqual(item.entitlement, .free)
            XCTAssertEqual(item.comfortLevel, .gentle)
        }
        s.send(.begin, at: t0)
        XCTAssertNotEqual(s.phase, .exhausted)
    }

    func testPreferredGoalsComeFirst() {
        let s = session(.reigniteSpark, policy: EntitlementPolicy(ownedProducts: [.lifetime]),
                        filter: DeckFilter(maxComfort: .bold, preferredGoals: [.fun]))
        let goals = s.deck.remaining.map { library.item(id: $0)!.goals.contains(.fun) }
        let firstNonMatch = goals.firstIndex(of: false) ?? goals.count
        XCTAssertFalse(goals[firstNonMatch...].contains(true), "fun cards should all precede the rest")
        XCTAssertGreaterThan(firstNonMatch, 0)
    }

    func testSameSeedGivesSameDeckDifferentSeedDiffers() {
        let a = session(.fallInLoveAgain, seed: 7).deck
        let b = session(.fallInLoveAgain, seed: 7).deck
        let c = session(.fallInLoveAgain, seed: 8).deck
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testExhaustedDeckIsHandledAndCanReshuffle() {
        var s = session(.theUnspoken)
        s.send(.begin, at: t0)
        var guardCount = 0
        while s.phase != .exhausted && guardCount < 200 {
            if case .handoff = s.phase { s.send(.confirmHandoff, at: t0) } else { s.send(.complete, at: t0) }
            guardCount += 1
        }
        XCTAssertEqual(s.phase, .exhausted)
        XCTAssertEqual(s.completedItemIDs.count, 25)
        XCTAssertFalse(s.send(.complete, at: t0))
        XCTAssertTrue(s.send(.reshuffle, at: t0))
        XCTAssertEqual(s.phase, .handoff(to: s.currentPlayer))
    }

    // MARK: Truth or Dare

    func testTruthOrDareDrawsChosenCategory() {
        var s = session(.truthOrDare)
        s.send(.begin, at: t0)
        s.send(.confirmHandoff, at: t0)
        XCTAssertEqual(s.phase, .choosingTruthOrDare(player: 0))
        s.send(.choose(.dare), at: t0)
        XCTAssertEqual(s.currentItem?.category, "dare")
        s.send(.complete, at: t0)
        s.send(.confirmHandoff, at: t0)
        s.send(.choose(.truth), at: t0)
        XCTAssertEqual(s.currentItem?.category, "truth")
    }

    func testTruthOrDareNoticeWhenCategoryEmpty() {
        var s = session(.truthOrDare, filter: DeckFilter(maxComfort: .bold, categories: ["truth"]))
        s.send(.begin, at: t0)
        s.send(.confirmHandoff, at: t0)
        s.send(.choose(.dare), at: t0)
        XCTAssertEqual(s.notice, .noMoreCards(.dare))
        XCTAssertEqual(s.phase, .choosingTruthOrDare(player: 0))
    }

    // MARK: Know Your Partner privacy

    func testPredictionHidesAnswersUntilBothConfirm() {
        var s = session(.knowYourPartner)
        s.send(.begin, at: t0)
        s.send(.confirmHandoff, at: t0)
        guard case .privateAnswer(let id, let answerer) = s.phase else { return XCTFail("expected private answer") }
        XCTAssertEqual(answerer, 0)
        XCTAssertFalse(s.send(.submitAnswer("   "), at: t0), "blank answers rejected")
        XCTAssertTrue(s.send(.submitAnswer("Hiking and pancakes"), at: t0))
        XCTAssertEqual(s.phase, .answerHandoff(itemID: id, to: 1))
        XCTAssertNil(s.revealedAnswers, "answer hidden during handoff")
        s.send(.confirmHandoff, at: t0)
        XCTAssertEqual(s.phase, .privateGuess(itemID: id, predictor: 1))
        XCTAssertNil(s.revealedAnswers)
        s.send(.submitGuess("Pancakes in bed"), at: t0)
        XCTAssertNil(s.revealedAnswers)
        s.send(.confirmReveal(player: 0), at: t0)
        XCTAssertEqual(s.phase, .awaitingReveal(itemID: id, confirmed: [0]))
        XCTAssertNil(s.revealedAnswers, "one confirmation is not enough")
        s.send(.confirmReveal(player: 0), at: t0)
        XCTAssertNil(s.revealedAnswers, "the same partner confirming twice is not enough")
        s.send(.confirmReveal(player: 1), at: t0)
        XCTAssertEqual(s.revealedAnswers?.answer, "Hiking and pancakes")
        XCTAssertEqual(s.revealedAnswers?.guess, "Pancakes in bed")
        s.send(.complete, at: t0)
        XCTAssertFalse(s.holdsPrivateText, "answers cleared after the round")
        XCTAssertEqual(s.phase, .handoff(to: 1), "roles swap")
    }

    func testSkippingPredictionDiscardsAnswers() {
        var s = session(.knowYourPartner)
        s.send(.begin, at: t0)
        s.send(.confirmHandoff, at: t0)
        s.send(.submitAnswer("secret"), at: t0)
        XCTAssertTrue(s.holdsPrivateText)
        s.send(.skip, at: t0)
        XCTAssertFalse(s.holdsPrivateText)
    }

    func testAnswersAreTruncated() {
        var s = session(.knowYourPartner)
        s.send(.begin, at: t0)
        s.send(.confirmHandoff, at: t0)
        s.send(.submitAnswer(String(repeating: "a", count: 2_000)), at: t0)
        s.send(.confirmHandoff, at: t0)
        s.send(.submitGuess("b"), at: t0)
        s.send(.confirmReveal(player: 0), at: t0)
        s.send(.confirmReveal(player: 1), at: t0)
        XCTAssertEqual(s.revealedAnswers?.answer.count, GameSession.maxAnswerLength)
    }

    // MARK: Roulette and daily

    func testRouletteFiltersAndSpinAgain() {
        var s = session(.dateNightRoulette, policy: EntitlementPolicy(ownedProducts: [.coreLibrary]),
                        filter: DeckFilter(maxComfort: .bold, categories: ["food"], maxDurationMinutes: 45))
        s.send(.begin, at: t0)
        XCTAssertEqual(s.phase, .rouletteIdle)
        s.send(.spin, at: t0)
        let first = s.currentItem!
        XCTAssertEqual(first.category, "food")
        XCTAssertLessThanOrEqual(first.durationMinutes, 45)
        s.send(.spin, at: t0)
        XCTAssertNotEqual(s.currentItem, first)
        XCTAssertEqual(s.skippedItemIDs, [first.id])
        s.send(.complete, at: t0)
        XCTAssertEqual(s.phase, .finished)
        XCTAssertEqual(s.completedItemIDs.count, 1)
    }

    func testDailyChosenDayFinishesAfterCompletion() {
        let day3 = library.dailyActivities[2]
        var s = session(.thirtyDays, filter: DeckFilter(maxComfort: .bold, itemIDs: [day3.id]))
        s.send(.begin, at: t0)
        XCTAssertEqual(s.currentItem, day3)
        s.send(.complete, at: t0)
        XCTAssertEqual(s.phase, .finished)
    }

    func testLockedDayIsNotDealtOnFreePlan() {
        let day20 = library.dailyActivities[19]
        var s = session(.thirtyDays, filter: DeckFilter(maxComfort: .bold, itemIDs: [day20.id]))
        s.send(.begin, at: t0)
        XCTAssertEqual(s.phase, .exhausted)
    }

    // MARK: Timing

    func testPauseStopsTheClockAndTimeIsASoftTarget() {
        var s = session(.reigniteSpark)
        s.send(.begin, at: t0)
        s.send(.pause, at: t0.addingTimeInterval(60))
        XCTAssertEqual(s.elapsedSeconds(at: t0.addingTimeInterval(600)), 60, accuracy: 0.001)
        s.send(.resume, at: t0.addingTimeInterval(600))
        XCTAssertFalse(s.isTimeUp(at: t0.addingTimeInterval(800)))
        XCTAssertTrue(s.isTimeUp(at: t0.addingTimeInterval(841)))
        XCTAssertTrue(s.send(.confirmHandoff, at: t0.addingTimeInterval(900)), "play continues after time is up")
        s.send(.end, at: t0.addingTimeInterval(900))
        XCTAssertEqual(s.summary(at: t0.addingTimeInterval(900)).durationSeconds, 360)
    }

    func testStageFiltersCards() {
        let new = session(.fallInLoveAgain, policy: EntitlementPolicy(ownedProducts: [.lifetime]),
                          filter: DeckFilter(maxComfort: .bold, stage: .gettingCloser))
        XCTAssertFalse(new.deck.remaining.contains { library.item(id: $0)?.stage == .established })
        let est = session(.fallInLoveAgain, policy: EntitlementPolicy(ownedProducts: [.lifetime]),
                          filter: DeckFilter(maxComfort: .bold, stage: .inLove))
        XCTAssertFalse(est.deck.remaining.contains { library.item(id: $0)?.stage == .new })
        let all = session(.fallInLoveAgain, policy: EntitlementPolicy(ownedProducts: [.lifetime]))
        XCTAssertEqual(all.deck.count, 60)
    }

    func testGettingCloserDealsRoundsInOrder() {
        let s = session(.gettingCloser, policy: EntitlementPolicy(ownedProducts: [.lifetime]))
        let rounds = s.deck.remaining.compactMap { library.item(id: $0)?.category }
        XCTAssertEqual(rounds, rounds.sorted(), "every round-1 card comes before round 2, and so on")
        XCTAssertEqual(rounds.count, 50)
    }

    func testThirtyDaysIgnoresStage() {
        let day4 = library.dailyActivities[3]
        var s = session(.thirtyDays, filter: DeckFilter(maxComfort: .bold, itemIDs: [day4.id], stage: .gettingCloser))
        s.send(.begin, at: t0)
        XCTAssertEqual(s.currentItem, day4)
    }

    func testNicknameFallbacks() {
        let c = SessionConfig(gameID: .reigniteSpark, nicknames: ["  ", "Sam"], seed: 1)
        XCTAssertEqual(c.name(of: 0), "Partner 1")
        XCTAssertEqual(c.name(of: 1), "Sam")
        XCTAssertEqual(SessionConfig(gameID: .reigniteSpark, durationMinutes: 7, seed: 1).durationMinutes, 10)
    }

    // MARK: Restoration

    func testSnapshotRoundTripsAndOmitsPrivateAnswers() throws {
        var s = session(.knowYourPartner)
        s.send(.begin, at: t0)
        s.send(.confirmHandoff, at: t0)
        let id = s.currentItemID!
        s.send(.submitAnswer("very private words"), at: t0.addingTimeInterval(30))
        let snap = try XCTUnwrap(s.snapshot(at: t0.addingTimeInterval(30)))
        let data = try JSONEncoder().encode(snap)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("very private words"))

        let decoded = try JSONDecoder().decode(SessionSnapshot.self, from: data)
        let restored = try XCTUnwrap(GameSession(snapshot: decoded, library: library, policy: .freeOnly))
        XCTAssertTrue(restored.isPaused)
        XCTAssertEqual(restored.phase, .handoff(to: 0))
        XCTAssertEqual(restored.deck.remaining.first, id, "the interrupted card is dealt again")
        XCTAssertFalse(restored.holdsPrivateText)
        XCTAssertEqual(restored.elapsedSeconds(at: t0.addingTimeInterval(10_000)), 30, accuracy: 0.001)
    }

    func testRestoreDropsCardsNoLongerUnlocked() throws {
        var s = session(.reigniteSpark, policy: EntitlementPolicy(ownedProducts: [.lifetime]))
        s.send(.begin, at: t0)
        let snap = try XCTUnwrap(s.snapshot(at: t0))
        let restored = try XCTUnwrap(GameSession(snapshot: snap, library: library, policy: .freeOnly))
        for id in restored.deck.remaining {
            XCTAssertEqual(library.item(id: id)?.entitlement, .free)
        }
    }

    func testNoSnapshotForFinishedSession() {
        var s = session(.reigniteSpark)
        XCTAssertNil(s.snapshot(at: t0))
        s.send(.begin, at: t0)
        s.send(.end, at: t0)
        XCTAssertNil(s.snapshot(at: t0))
    }
}
