import Foundation

// Real-time play between two devices (the app carries it over a Game Center match).
//
// Model: the host (who sent the invite) is player 0 and is authoritative. Both devices build the same
// `GameSession` from the same config, seed and entitlements, so their decks are identical. The guest sends
// action *requests*; the host applies each one and broadcasts the accepted action with a sequence number.
// Everyone applies accepted actions in order, so the two sessions never diverge.
//
// Privacy: typed Know Your Partner answers never travel until both partners confirmed the reveal.
// Then each device sends only its own text, once, straight to the other device. Nothing is stored.
// Typed replies to an open card (`reply`) are sent as soon as the person taps Send, and are shown on
// both phones for that card only. They are kept in memory until the next card and never saved.

/// Bumped whenever the message format changes. Both devices must match.
public let remoteProtocolVersion = 2

/// An action that can travel between devices. Private text is never included.
public enum RemoteAction: Codable, Equatable, Sendable {
    case begin
    case confirmHandoff
    case choose(TruthOrDareChoice)
    case complete
    case skip
    /// The answerer finished typing. The text stays on their device until the reveal.
    case answerSubmitted
    /// The predictor finished typing. The text stays on their device until the reveal.
    case guessSubmitted
    case confirmReveal(player: Int)
    case spin
    case pause
    case resume
    case reshuffle
    case end
}

/// Everything sent over the match.
public enum RemoteMessage: Codable, Equatable, Sendable {
    /// First message from each side. The content fingerprint makes sure both have the same cards.
    case hello(protocolVersion: Int, contentFingerprint: String, nickname: String)
    /// Host → guest: start this session. `hostProducts` decides which cards are in the deck (host's library).
    case start(config: SessionConfig, hostProducts: Set<StoreProduct>)
    /// Guest → host: please apply this.
    case request(RemoteAction)
    /// Host → guest: this action was accepted as number `seq`.
    case accepted(seq: Int, action: RemoteAction)
    /// After both confirmed the reveal: my own answer or guess for this card.
    case revealText(itemID: String, text: String)
    /// A typed answer or reply to the open card, shown right away on both phones (this card only).
    case reply(itemID: String, text: String)
    /// The other person left or ended the session.
    case leave

    public func encoded() throws -> Data { try JSONEncoder().encode(self) }
    public static func decode(_ data: Data) throws -> RemoteMessage { try JSONDecoder().decode(RemoteMessage.self, from: data) }
}

public enum RemoteRole: Sendable, Equatable {
    case host, guest
    public var player: Int { self == .host ? 0 : 1 }
}

public enum RemoteHandshakeError: Error, Equatable, Sendable, CustomStringConvertible {
    case protocolMismatch
    case contentMismatch

    public var description: String {
        switch self {
        case .protocolMismatch, .contentMismatch:
            return "You're on different versions of LoveQuest. Update the app on both phones, then try again."
        }
    }
}

extension ContentLibrary {
    /// A short, stable fingerprint of the bundled cards (IDs and text). Equal on two devices only if
    /// both have exactly the same content, which remote play requires.
    public var fingerprint: String {
        var hash: UInt64 = 0xcbf29ce484222325 // FNV-1a
        for item in items.sorted(by: { $0.id < $1.id }) {
            for byte in (item.id + "|" + item.text + "\n").utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x100000001b3
            }
        }
        return String(hash, radix: 16)
    }
}

/// Which cards a remote session may use. Guess, marked in docs: the host's unlocked cards
/// (free cards plus anything the host bought). The guest's own purchases don't change it.
public enum RemoteEntitlements {
    public static func policy(hostProducts: Set<StoreProduct>) -> EntitlementPolicy {
        EntitlementPolicy(ownedProducts: hostProducts)
    }
}

/// A typed answer to the open card, from either player. Lives in memory for that card only.
public struct RemoteReply: Equatable, Sendable {
    public let player: Int
    public let text: String
}

/// One side of a remote session. Pure value type: feed it local taps and incoming messages,
/// send what it returns, render `session.phase` and `canAct(_:)`.
public struct RemoteSession: Sendable {
    public let role: RemoteRole
    public private(set) var session: GameSession
    /// Highest accepted sequence number applied (host: last issued).
    public private(set) var lastSeq = 0
    /// True once the other person left.
    public private(set) var partnerLeft = false

    /// Out-of-order accepted actions the guest is holding until the gap fills.
    private var pending: [Int: RemoteAction] = [:]
    // Ephemeral text for the current card only. Never persisted or logged.
    private var myText: (itemID: String, text: String)?
    private var partnerText: (itemID: String, text: String)?
    private var sentRevealFor: String?
    /// Typed answers to the open card, in the order they were sent. Cleared on every new card.
    public private(set) var replies: [RemoteReply] = []
    private var repliesItemID: String?

    /// Keeps a card's thread short; plenty for a conversation about one question.
    public static let maxRepliesPerCard = 40

    public var localPlayer: Int { role.player }
    public var partnerPlayer: Int { 1 - role.player }

    /// Host: create the session and the `start` message for the guest.
    public static func host(config: SessionConfig, hostProducts: Set<StoreProduct>,
                            library: ContentLibrary) -> (RemoteSession, RemoteMessage) {
        var cfg = config
        cfg.firstPlayer = 0
        let s = GameSession(config: cfg, library: library, policy: RemoteEntitlements.policy(hostProducts: hostProducts))
        return (RemoteSession(role: .host, session: s), .start(config: cfg, hostProducts: hostProducts))
    }

    /// Guest: build the identical session from the host's `start` message.
    public static func guest(start: RemoteMessage, library: ContentLibrary) -> RemoteSession? {
        guard case .start(let config, let products) = start else { return nil }
        let s = GameSession(config: config, library: library, policy: RemoteEntitlements.policy(hostProducts: products))
        return RemoteSession(role: .guest, session: s)
    }

    /// Checks the other side's hello.
    public static func checkHello(_ message: RemoteMessage, library: ContentLibrary) -> Result<String, RemoteHandshakeError>? {
        guard case .hello(let version, let fingerprint, let nickname) = message else { return nil }
        guard version == remoteProtocolVersion else { return .failure(.protocolMismatch) }
        guard fingerprint == library.fingerprint else { return .failure(.contentMismatch) }
        return .success(String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24)))
    }

    init(role: RemoteRole, session: GameSession) {
        self.role = role
        self.session = session
    }

    // MARK: Whose turn

    /// Whether this device may take the action now. Turn-specific steps belong to one person;
    /// shared steps (next, skip, pause, end, spin) are open to both.
    public func canAct(_ action: RemoteAction) -> Bool {
        Self.isAllowed(action, by: localPlayer, in: session.phase)
    }

    static func isAllowed(_ action: RemoteAction, by player: Int, in phase: SessionPhase) -> Bool {
        switch (action, phase) {
        case (.confirmHandoff, .handoff(let to)), (.confirmHandoff, .answerHandoff(_, let to)):
            return to == player
        case (.choose, .choosingTruthOrDare(let p)):
            return p == player
        case (.answerSubmitted, .privateAnswer(_, let answerer)):
            return answerer == player
        case (.guessSubmitted, .privateGuess(_, let predictor)):
            return predictor == player
        case (.confirmReveal(let p), .awaitingReveal):
            return p == player
        case (.begin, _):
            return player == 0 // the host starts
        default:
            return true
        }
    }

    // MARK: Local taps

    /// A tap on this device. `text` is the typed answer or guess for `answerSubmitted` / `guessSubmitted`.
    /// Returns the messages to send. Host applies immediately; guest waits for `accepted`.
    public mutating func local(_ action: RemoteAction, text: String? = nil, at now: Date = Date()) -> [RemoteMessage] {
        guard !partnerLeft, canAct(action) else { return [] }
        if action == .answerSubmitted || action == .guessSubmitted {
            guard let id = session.currentItemID, let clean = GameSession.sanitize(text ?? "") else { return [] }
            myText = (id, clean)
        }
        switch role {
        case .guest:
            return [.request(action)]
        case .host:
            return applyAsHost(action, from: localPlayer, at: now)
        }
    }

    // MARK: Typed answers

    /// Whether a typed answer can be sent now: on an open card that isn't a private Know Your Partner step.
    public var canReply: Bool {
        guard !partnerLeft, !session.isPaused, replyableItemID != nil else { return false }
        return replies.count < Self.maxRepliesPerCard || repliesItemID != replyableItemID
    }

    /// Sends a typed answer to the open card. Shows on this phone at once; returns the message to send.
    public mutating func reply(_ text: String) -> [RemoteMessage] {
        guard canReply, let id = replyableItemID, let clean = GameSession.sanitize(text) else { return [] }
        addReply(RemoteReply(player: localPlayer, text: clean), for: id)
        return [.reply(itemID: id, text: clean)]
    }

    private var replyableItemID: String? {
        switch session.phase {
        case .card(let id, _), .rouletteResult(let id), .revealed(let id): return id
        default: return nil
        }
    }

    private mutating func addReply(_ reply: RemoteReply, for id: String) {
        if repliesItemID != id {
            replies = []
            repliesItemID = id
        }
        guard replies.count < Self.maxRepliesPerCard else { return }
        replies.append(reply)
    }

    // MARK: Incoming

    public mutating func receive(_ message: RemoteMessage, at now: Date = Date()) -> [RemoteMessage] {
        switch (message, role) {
        case (.request(let action), .host):
            // Never trust a request the guest isn't allowed to make.
            guard Self.isAllowed(action, by: partnerPlayer, in: session.phase) else { return [] }
            return applyAsHost(action, from: partnerPlayer, at: now)
        case (.accepted(let seq, let action), .guest):
            guard seq > lastSeq else { return [] }
            pending[seq] = action
            var out: [RemoteMessage] = []
            while let next = pending.removeValue(forKey: lastSeq + 1) {
                lastSeq += 1
                apply(next, at: now)
                out += revealIfReady()
            }
            return out
        case (.revealText(let id, let text), _):
            guard case .revealed(let current) = session.phase, current == id,
                  let clean = GameSession.sanitize(text) else { return [] }
            partnerText = (id, clean)
            return []
        case (.reply(let id, let text), _):
            guard !partnerLeft, replyableItemID == id, let clean = GameSession.sanitize(text) else { return [] }
            addReply(RemoteReply(player: partnerPlayer, text: clean), for: id)
            return []
        case (.leave, _):
            partnerLeft = true
            if session.phase != .finished { session.send(.end, at: now) }
            clearText()
            return []
        default:
            return []
        }
    }

    /// Call when this device leaves. Ends the local session and tells the other person.
    public mutating func leave(at now: Date = Date()) -> [RemoteMessage] {
        if session.phase != .finished { session.send(.end, at: now) }
        clearText()
        return partnerLeft ? [] : [.leave]
    }

    // MARK: Reveal

    /// Both texts, available only once both partners confirmed the reveal and both texts arrived.
    public var revealedAnswers: (answer: String, guess: String)? {
        guard case .revealed(let id) = session.phase,
              let mine = myText, mine.itemID == id,
              let theirs = partnerText, theirs.itemID == id else { return nil }
        // In Know Your Partner the answerer stays `currentPlayer` for the whole round.
        let iAnswered = session.currentPlayer == localPlayer
        return iAnswered ? (mine.text, theirs.text) : (theirs.text, mine.text)
    }

    /// Whether any typed text is held in memory (for tests; never exposes content).
    public var holdsPrivateText: Bool { myText != nil || partnerText != nil || !replies.isEmpty }

    // MARK: Private

    private mutating func applyAsHost(_ action: RemoteAction, from player: Int, at now: Date) -> [RemoteMessage] {
        guard apply(action, at: now) else { return [] }
        lastSeq += 1
        return [.accepted(seq: lastSeq, action: action)] + revealIfReady()
    }

    @discardableResult
    private mutating func apply(_ action: RemoteAction, at now: Date) -> Bool {
        let before = session.currentItemID
        let ok = session.send(Self.sessionAction(for: action), at: now)
        if session.currentItemID != before || session.phase == .finished { clearText() }
        return ok
    }

    private mutating func revealIfReady() -> [RemoteMessage] {
        guard case .revealed(let id) = session.phase, sentRevealFor != id,
              let mine = myText, mine.itemID == id else { return [] }
        sentRevealFor = id
        return [.revealText(itemID: id, text: mine.text)]
    }

    private mutating func clearText() {
        myText = nil
        partnerText = nil
        sentRevealFor = nil
        replies = []
        repliesItemID = nil
    }

    /// The shared session only ever holds a placeholder for typed text; the real text stays in `myText`.
    static let sealedPlaceholder = "•"

    static func sessionAction(for action: RemoteAction) -> SessionAction {
        switch action {
        case .begin: return .begin
        case .confirmHandoff: return .confirmHandoff
        case .choose(let c): return .choose(c)
        case .complete: return .complete
        case .skip: return .skip
        case .answerSubmitted: return .submitAnswer(sealedPlaceholder)
        case .guessSubmitted: return .submitGuess(sealedPlaceholder)
        case .confirmReveal(let p): return .confirmReveal(player: p)
        case .spin: return .spin
        case .pause: return .pause
        case .resume: return .resume
        case .reshuffle: return .reshuffle
        case .end: return .end
        }
    }
}

/// A short code two people type to find each other through Game Center, without sending an invite.
/// Both phones ask Game Center for a two-player match in the same player group, so only phones using
/// the same code (and the same app version) are matched.
public enum RemoteRoomCode {
    public static let length = 6

    /// A random code with no leading zero, so it reads the same however it's typed.
    public static func make<G: RandomNumberGenerator>(using generator: inout G) -> String {
        String(Int.random(in: 100_000...999_999, using: &generator))
    }

    public static func make() -> String {
        var g = SystemRandomNumberGenerator()
        return make(using: &g)
    }

    /// Keeps only digits, so "123 456" and "123-456" work. Returns nil unless it's a full code.
    public static func normalize(_ typed: String) -> String? {
        let digits = typed.filter(\.isASCII).filter(\.isNumber)
        guard digits.count == length, digits.first != "0" else { return nil }
        return digits
    }

    /// The Game Center player group for a code. Offset so it can't clash with group 0 (everyone).
    public static func playerGroup(for code: String) -> Int? {
        guard let clean = normalize(code), let n = Int(clean) else { return nil }
        return 4_200_000_000 + n
    }
}
