import XCTest
@testable import LoveQuestCore

final class RemotePlayTests: XCTestCase {
    var library: ContentLibrary!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        library = try ContentLibrary.bundled()
    }

    /// Two devices joined by a perfect in-memory link. Every message is JSON round-tripped like the real wire.
    struct Pair {
        var host: RemoteSession
        var guest: RemoteSession
        var wire: [String] = []   // every message that crossed, for privacy checks

        mutating func deliver(_ messages: [RemoteMessage], toGuest: Bool) {
            var queue = messages.map { ($0, toGuest) }
            while !queue.isEmpty {
                let (msg, toG) = queue.removeFirst()
                let data = try! msg.encoded()
                wire.append(String(decoding: data, as: UTF8.self))
                let decoded = try! RemoteMessage.decode(data)
                if toG {
                    queue += guest.receive(decoded).map { ($0, false) }
                } else {
                    queue += host.receive(decoded).map { ($0, true) }
                }
            }
        }
        mutating func hostTap(_ a: RemoteAction, text: String? = nil) { deliver(host.local(a, text: text), toGuest: true) }
        mutating func guestTap(_ a: RemoteAction, text: String? = nil) { deliver(guest.local(a, text: text), toGuest: false) }
        var inSync: Bool {
            host.session.phase == guest.session.phase && host.session.deck == guest.session.deck
                && host.session.completedItemIDs == guest.session.completedItemIDs
                && host.session.skippedItemIDs == guest.session.skippedItemIDs
        }
    }

    func makePair(_ game: GameID, products: Set<StoreProduct> = [], seed: UInt64 = 7) -> Pair {
        let config = SessionConfig(gameID: game, nicknames: ["Ana", "Ben"], filter: DeckFilter(maxComfort: .bold), seed: seed)
        let (host, start) = RemoteSession.host(config: config, hostProducts: products, library: library)
        let data = try! start.encoded()
        let guest = RemoteSession.guest(start: try! RemoteMessage.decode(data), library: library)!
        return Pair(host: host, guest: guest)
    }

    func testBothDevicesBuildTheSameDeck() {
        for game in GameID.allCases {
            let p = makePair(game, products: [.lifetime])
            XCTAssertEqual(p.host.session.deck, p.guest.session.deck, "\(game)")
            XCTAssertEqual(p.host.localPlayer, 0)
            XCTAssertEqual(p.guest.localPlayer, 1)
        }
    }

    func testTurnsSyncAndOnlyTheRightPersonCanAct() {
        var p = makePair(.reigniteSpark)
        XCTAssertTrue(p.guest.local(.begin).isEmpty, "only the host starts")
        p.hostTap(.begin)
        XCTAssertEqual(p.guest.session.phase, .handoff(to: 0))
        XCTAssertTrue(p.guest.local(.confirmHandoff).isEmpty, "not the guest's turn")
        p.hostTap(.confirmHandoff)
        guard case .card(let first, 0) = p.guest.session.phase else { return XCTFail("\(p.guest.session.phase)") }
        p.guestTap(.complete) // shared step: either person may tap Next
        XCTAssertEqual(p.host.session.completedItemIDs, [first])
        XCTAssertEqual(p.host.session.phase, .handoff(to: 1))
        p.guestTap(.confirmHandoff)
        p.hostTap(.skip)
        XCTAssertTrue(p.inSync)
        XCTAssertEqual(p.host.session.skippedItemIDs.count, 1)
        p.hostTap(.pause)
        XCTAssertTrue(p.guest.session.isPaused)
        p.guestTap(.resume)
        XCTAssertFalse(p.host.session.isPaused)
        p.guestTap(.end)
        XCTAssertEqual(p.host.session.phase, .finished)
        XCTAssertTrue(p.inSync)
    }

    func testHostRejectsForgedGuestRequests() {
        var p = makePair(.truthOrDare)
        p.hostTap(.begin)
        // A modified guest app tries to act on the host's turn.
        XCTAssertTrue(p.host.receive(.request(.confirmHandoff)).isEmpty)
        XCTAssertTrue(p.host.receive(.request(.confirmReveal(player: 0))).isEmpty)
        XCTAssertEqual(p.host.session.phase, .handoff(to: 0))
    }

    func testKnowYourPartnerKeepsTextPrivateUntilBothConfirm() {
        var p = makePair(.knowYourPartner)
        p.hostTap(.begin)
        p.hostTap(.confirmHandoff)
        guard case .privateAnswer(let id, 0) = p.guest.session.phase else { return XCTFail() }
        p.hostTap(.answerSubmitted, text: "Pancakes on Sunday")
        p.guestTap(.confirmHandoff)
        p.guestTap(.guessSubmitted, text: "Waffles")
        XCTAssertEqual(p.host.session.phase, .awaitingReveal(itemID: id, confirmed: []))
        p.hostTap(.confirmReveal(player: 0))
        XCTAssertFalse(p.wire.joined().contains("Pancakes"), "nothing sent before both confirm")
        XCTAssertFalse(p.wire.joined().contains("Waffles"))
        XCTAssertTrue(p.guest.local(.confirmReveal(player: 0)).isEmpty, "can't confirm for the other person")
        p.guestTap(.confirmReveal(player: 1))
        XCTAssertEqual(p.host.revealedAnswers?.answer, "Pancakes on Sunday")
        XCTAssertEqual(p.host.revealedAnswers?.guess, "Waffles")
        XCTAssertEqual(p.guest.revealedAnswers?.answer, "Pancakes on Sunday")
        XCTAssertEqual(p.guest.revealedAnswers?.guess, "Waffles")
        // The shared sessions only ever saw a placeholder.
        XCTAssertEqual(p.host.session.revealedAnswers?.answer, RemoteSession.sealedPlaceholder)
        p.hostTap(.complete)
        XCTAssertFalse(p.host.holdsPrivateText)
        XCTAssertFalse(p.guest.holdsPrivateText)
        XCTAssertTrue(p.inSync)
    }

    func testGuestAppliesOutOfOrderMessagesInOrder() {
        var p = makePair(.reigniteSpark)
        let begin = p.host.local(.begin)
        let confirm = p.host.local(.confirmHandoff)
        _ = p.guest.receive(confirm[0])
        XCTAssertEqual(p.guest.session.phase, .ready, "waits for the missing message")
        _ = p.guest.receive(begin[0])
        XCTAssertTrue(p.inSync)
        _ = p.guest.receive(begin[0])
        XCTAssertTrue(p.inSync, "duplicates are ignored")
    }

    func testDeckUsesHostsLibrary() {
        let free = makePair(.reigniteSpark)
        let paid = makePair(.reigniteSpark, products: [.lifetime])
        let freeIDs = Set(free.guest.session.deck.remaining)
        XCTAssertTrue(freeIDs.allSatisfy { library.item(id: $0)?.entitlement == .free })
        XCTAssertGreaterThan(paid.guest.session.deck.remaining.count, free.guest.session.deck.remaining.count,
                             "the host's purchases unlock cards for the guest during the session")
    }

    func testLeavingEndsBothSides() {
        var p = makePair(.dateNightRoulette)
        p.hostTap(.begin)
        p.hostTap(.spin)
        p.deliver(p.guest.leave(), toGuest: false)
        XCTAssertTrue(p.host.partnerLeft)
        XCTAssertEqual(p.host.session.phase, .finished)
        XCTAssertTrue(p.host.local(.spin).isEmpty)
    }

    func testHandshakeChecksVersionAndContent() {
        let ok = RemoteMessage.hello(protocolVersion: remoteProtocolVersion, contentFingerprint: library.fingerprint, nickname: "  Ben ")
        XCTAssertEqual(try RemoteSession.checkHello(ok, library: library)?.get(), "Ben")
        let old = RemoteMessage.hello(protocolVersion: remoteProtocolVersion, contentFingerprint: "abc", nickname: "")
        if case .failure(let e)? = RemoteSession.checkHello(old, library: library) { XCTAssertEqual(e, .contentMismatch) } else { XCTFail() }
        let newer = RemoteMessage.hello(protocolVersion: remoteProtocolVersion + 1, contentFingerprint: library.fingerprint, nickname: "")
        if case .failure(let e)? = RemoteSession.checkHello(newer, library: library) { XCTAssertEqual(e, .protocolMismatch) } else { XCTFail() }
    }

    func testTypedRepliesShowOnBothPhonesForTheOpenCardOnly() {
        var p = makePair(.reigniteSpark)
        XCTAssertFalse(p.host.canReply, "nothing to answer before the first card")
        XCTAssertTrue(p.host.reply("hi").isEmpty)
        p.hostTap(.begin)
        p.hostTap(.confirmHandoff)
        guard case .card(let first, 0) = p.host.session.phase else { return XCTFail("\(p.host.session.phase)") }
        p.deliver(p.host.reply("  The beach trip  "), toGuest: true)
        p.deliver(p.guest.reply("I loved that one"), toGuest: false)
        let expected = [RemoteReply(player: 0, text: "The beach trip"), RemoteReply(player: 1, text: "I loved that one")]
        XCTAssertEqual(p.host.replies, expected)
        XCTAssertEqual(p.guest.replies, expected)
        XCTAssertTrue(p.guest.reply("   ").isEmpty, "blank replies aren't sent")
        // A reply for an old card is ignored.
        p.guestTap(.complete)
        XCTAssertTrue(p.host.replies.isEmpty && p.guest.replies.isEmpty, "cleared on the next card")
        XCTAssertTrue(p.host.receive(.reply(itemID: first, text: "late")).isEmpty)
        XCTAssertTrue(p.host.replies.isEmpty)
        XCTAssertTrue(p.inSync)
    }

    func testRepliesAreLimitedAndStopWhenPausedOrLeft() {
        var p = makePair(.dateNightRoulette)
        p.hostTap(.begin)
        p.hostTap(.spin)
        XCTAssertTrue(p.guest.canReply)
        let long = String(repeating: "x", count: GameSession.maxAnswerLength + 50)
        p.deliver(p.guest.reply(long), toGuest: false)
        XCTAssertEqual(p.host.replies.first?.text.count, GameSession.maxAnswerLength)
        for i in 0..<(RemoteSession.maxRepliesPerCard + 5) { p.deliver(p.host.reply("\(i)"), toGuest: true) }
        XCTAssertEqual(p.guest.replies.count, RemoteSession.maxRepliesPerCard)
        XCTAssertFalse(p.host.canReply)
        p.hostTap(.spin)
        XCTAssertTrue(p.host.canReply, "a new card starts a new thread")
        p.hostTap(.pause)
        XCTAssertFalse(p.guest.canReply)
        p.guestTap(.resume)
        p.deliver(p.guest.leave(), toGuest: false)
        XCTAssertFalse(p.host.canReply)
        XCTAssertFalse(p.host.holdsPrivateText)
    }

    func testKnowYourPartnerPrivateStepsTakeNoReplies() {
        var p = makePair(.knowYourPartner)
        p.hostTap(.begin)
        p.hostTap(.confirmHandoff)
        guard case .privateAnswer = p.host.session.phase else { return XCTFail("\(p.host.session.phase)") }
        XCTAssertFalse(p.host.canReply)
        XCTAssertFalse(p.guest.canReply)
    }

    func testRoomCodes() {
        var g = SeededGenerator(seed: 3)
        for _ in 0..<200 {
            let code = RemoteRoomCode.make(using: &g)
            XCTAssertEqual(RemoteRoomCode.normalize(code), code)
            XCTAssertNotNil(RemoteRoomCode.playerGroup(for: code))
        }
        XCTAssertEqual(RemoteRoomCode.normalize(" 123-456 "), "123456")
        XCTAssertNil(RemoteRoomCode.normalize("12345"))
        XCTAssertNil(RemoteRoomCode.normalize("012345"))
        XCTAssertNil(RemoteRoomCode.normalize("1234567"))
        XCTAssertEqual(RemoteRoomCode.playerGroup(for: "123 456"), RemoteRoomCode.playerGroup(for: "123456"))
        XCTAssertNotEqual(RemoteRoomCode.playerGroup(for: "123456"), RemoteRoomCode.playerGroup(for: "123457"))
    }
}
