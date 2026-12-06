import Foundation

public enum TruthOrDareChoice: String, Codable, CaseIterable, Sendable {
    case truth, dare
}

/// Everything chosen on the game setup screen.
public struct SessionConfig: Codable, Equatable, Sendable {
    public static let durationOptions = [5, 10, 20]

    public var gameID: GameID
    /// Optional nicknames for the two partners. Blank names fall back to "Partner 1" / "Partner 2".
    public var nicknames: [String]
    public var durationMinutes: Int
    public var filter: DeckFilter
    /// Index (0 or 1) of the partner who goes first.
    public var firstPlayer: Int
    public var seed: UInt64

    public init(gameID: GameID, nicknames: [String] = ["", ""], durationMinutes: Int = 10,
                filter: DeckFilter = DeckFilter(), firstPlayer: Int = 0, seed: UInt64 = SeededGenerator.randomSeed()) {
        self.gameID = gameID
        self.nicknames = Array((nicknames + ["", ""]).prefix(2))
        self.durationMinutes = SessionConfig.durationOptions.contains(durationMinutes) ? durationMinutes : 10
        self.filter = filter
        self.firstPlayer = firstPlayer == 1 ? 1 : 0
        self.seed = seed
    }

    public func name(of player: Int) -> String {
        let trimmed = nicknames[player].trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Partner \(player + 1)" : String(trimmed.prefix(24))
    }
}

/// Where the session is. Associated values are IDs only, never private answers.
public enum SessionPhase: Codable, Equatable, Sendable {
    case ready
    /// Pass-device screen. The named partner should take the device and confirm.
    case handoff(to: Int)
    case choosingTruthOrDare(player: Int)
    /// A visible card. `player` is nil for non-turn games.
    case card(itemID: String, player: Int?)
    /// Know Your Partner: the answerer privately types their answer.
    case privateAnswer(itemID: String, answerer: Int)
    /// Answer hidden; pass the device to the predictor.
    case answerHandoff(itemID: String, to: Int)
    /// The predictor privately types a guess.
    case privateGuess(itemID: String, predictor: Int)
    /// Both partners must confirm before anything is revealed.
    case awaitingReveal(itemID: String, confirmed: Set<Int>)
    case revealed(itemID: String)
    case rouletteIdle
    case rouletteResult(itemID: String)
    /// No eligible cards remain.
    case exhausted
    case finished
}

public enum SessionAction: Equatable, Sendable {
    case begin
    case confirmHandoff
    case choose(TruthOrDareChoice)
    /// "Next" / "We did it": marks the current card complete.
    case complete
    /// Skip without penalty.
    case skip
    case submitAnswer(String)
    case submitGuess(String)
    case confirmReveal(player: Int)
    case spin
    case pause
    case resume
    /// Start over with a fresh shuffle of every eligible card (offered when exhausted).
    case reshuffle
    case end
}

public enum SessionNotice: Equatable, Sendable {
    case noMoreCards(TruthOrDareChoice)
}

/// Participation-only summary. There is deliberately no score.
public struct SessionSummary: Codable, Equatable, Sendable {
    public let gameID: GameID
    public let completedItemIDs: [String]
    public let skippedItemIDs: [String]
    public let durationSeconds: Int
    public let endedAt: Date
}

/// Pure state machine for one play session. Feed it actions; render its `phase`.
public struct GameSession: Sendable {
    public static let maxAnswerLength = 500

    public let config: SessionConfig
    public let definition: GameDefinition
    public private(set) var phase: SessionPhase
    public private(set) var isPaused = false
    public private(set) var currentPlayer: Int
    public private(set) var completedItemIDs: [String] = []
    public private(set) var skippedItemIDs: [String] = []
    public private(set) var notice: SessionNotice?
    public private(set) var deck: PromptDeck

    private let library: ContentLibrary
    private let policy: EntitlementPolicy
    private var rng: SeededGenerator
    private var accumulatedSeconds: TimeInterval = 0
    private var runningSince: Date?
    // Ephemeral private answers. Held in memory only; never logged, persisted or snapshotted.
    private var privateAnswer: String?
    private var privateGuess: String?

    public init(config: SessionConfig, library: ContentLibrary, policy: EntitlementPolicy) {
        self.config = config
        self.definition = GameCatalog.definition(for: config.gameID)
        self.library = library
        self.policy = policy
        var rng = SeededGenerator(seed: config.seed)
        self.deck = PromptDeck.build(game: config.gameID, library: library, policy: policy, filter: config.filter, rng: &rng)
        self.rng = rng
        self.currentPlayer = config.firstPlayer
        self.phase = .ready
    }

    // MARK: Derived state

    public var currentItemID: String? {
        switch phase {
        case .card(let id, _), .privateAnswer(let id, _), .answerHandoff(let id, _), .privateGuess(let id, _),
             .awaitingReveal(let id, _), .revealed(let id), .rouletteResult(let id):
            return id
        default:
            return nil
        }
    }

    public var currentItem: ContentItem? { currentItemID.flatMap(library.item(id:)) }

    /// The private answer and guess, available only after both partners confirmed the reveal.
    public var revealedAnswers: (answer: String, guess: String)? {
        guard case .revealed = phase, let a = privateAnswer, let g = privateGuess else { return nil }
        return (a, g)
    }

    /// Whether a private answer exists in memory (for tests and debugging; never exposes content).
    public var holdsPrivateText: Bool { privateAnswer != nil || privateGuess != nil }

    public var otherPlayer: Int { 1 - currentPlayer }

    public func elapsedSeconds(at now: Date) -> TimeInterval {
        accumulatedSeconds + (runningSince.map { now.timeIntervalSince($0) } ?? 0)
    }

    /// The chosen duration is a gentle target, not a hard stop.
    public func isTimeUp(at now: Date) -> Bool {
        elapsedSeconds(at: now) >= TimeInterval(config.durationMinutes * 60)
    }

    public func remainingCount(for choice: TruthOrDareChoice) -> Int {
        deck.remaining.filter { library.item(id: $0)?.category == choice.rawValue }.count
    }

    public func summary(at now: Date) -> SessionSummary {
        SessionSummary(gameID: config.gameID, completedItemIDs: completedItemIDs, skippedItemIDs: skippedItemIDs,
                       durationSeconds: Int(elapsedSeconds(at: now).rounded()), endedAt: now)
    }

    // MARK: Actions

    /// Applies an action. Returns false (and changes nothing) when the action is not valid right now.
    @discardableResult
    public mutating func send(_ action: SessionAction, at now: Date = Date()) -> Bool {
        if case .finished = phase { return false }
        if isPaused {
            switch action {
            case .resume:
                isPaused = false
                runningSince = now
                return true
            case .end:
                finish(at: now)
                return true
            default:
                return false
            }
        }
        notice = nil

        switch (action, phase) {
        case (.pause, .ready), (.resume, _):
            return false
        case (.pause, _):
            isPaused = true
            if let since = runningSince { accumulatedSeconds += now.timeIntervalSince(since) }
            runningSince = nil
            return true
        case (.end, _):
            finish(at: now)
            return true

        case (.begin, .ready):
            runningSince = now
            switch definition.mechanic {
            case .turnPrompts, .prediction, .truthOrDare:
                phase = deckHasPlayableCards ? .handoff(to: currentPlayer) : .exhausted
            case .roulette:
                phase = .rouletteIdle
            case .daily:
                drawVisibleCard(player: nil)
            }
            return true

        case (.confirmHandoff, .handoff(let player)):
            currentPlayer = player
            switch definition.mechanic {
            case .truthOrDare:
                phase = .choosingTruthOrDare(player: player)
            case .prediction:
                if let id = deck.draw() {
                    phase = .privateAnswer(itemID: id, answerer: player)
                } else {
                    phase = .exhausted
                }
            default:
                drawVisibleCard(player: player)
            }
            return true

        case (.choose(let choice), .choosingTruthOrDare(let player)):
            let library = self.library // avoid overlapping access to self while mutating deck
            if let id = deck.draw(where: { library.item(id: $0)?.category == choice.rawValue }) {
                phase = .card(itemID: id, player: player)
            } else if deckHasPlayableCards {
                notice = .noMoreCards(choice)
            } else {
                phase = .exhausted
            }
            return true

        case (.submitAnswer(let text), .privateAnswer(let id, let answerer)):
            guard let clean = Self.sanitize(text) else { return false }
            privateAnswer = clean
            phase = .answerHandoff(itemID: id, to: 1 - answerer)
            return true

        case (.confirmHandoff, .answerHandoff(let id, let predictor)):
            phase = .privateGuess(itemID: id, predictor: predictor)
            return true

        case (.submitGuess(let text), .privateGuess(let id, _)):
            guard let clean = Self.sanitize(text) else { return false }
            privateGuess = clean
            phase = .awaitingReveal(itemID: id, confirmed: [])
            return true

        case (.confirmReveal(let player), .awaitingReveal(let id, var confirmed)):
            guard player == 0 || player == 1 else { return false }
            confirmed.insert(player)
            phase = confirmed.count == 2 ? .revealed(itemID: id) : .awaitingReveal(itemID: id, confirmed: confirmed)
            return true

        case (.complete, .card(let id, _)), (.complete, .revealed(let id)):
            completedItemIDs.append(id)
            advanceAfterCard(at: now)
            return true

        case (.complete, .rouletteResult(let id)):
            completedItemIDs.append(id)
            finish(at: now)
            return true

        case (.skip, .card(let id, _)), (.skip, .privateAnswer(let id, _)), (.skip, .answerHandoff(let id, _)),
             (.skip, .privateGuess(let id, _)), (.skip, .awaitingReveal(let id, _)), (.skip, .revealed(let id)):
            skippedItemIDs.append(id)
            advanceAfterCard(at: now)
            return true

        case (.skip, .choosingTruthOrDare(let player)):
            // Skipping the choice passes the turn without drawing.
            currentPlayer = 1 - player
            phase = .handoff(to: currentPlayer)
            return true

        case (.spin, .rouletteIdle):
            spinRoulette()
            return true

        case (.spin, .rouletteResult(let id)), (.skip, .rouletteResult(let id)):
            skippedItemIDs.append(id)
            spinRoulette()
            return true

        case (.reshuffle, .exhausted):
            deck = PromptDeck.build(game: config.gameID, library: library, policy: policy, filter: config.filter, rng: &rng)
            guard deckHasPlayableCards else { return false }
            switch definition.mechanic {
            case .roulette: phase = .rouletteIdle
            case .daily: drawVisibleCard(player: nil)
            default: phase = .handoff(to: currentPlayer)
            }
            return true

        default:
            return false
        }
    }

    // MARK: Helpers

    private var deckHasPlayableCards: Bool {
        if definition.mechanic == .truthOrDare {
            return deck.contains { id in
                let cat = library.item(id: id)?.category
                return cat == TruthOrDareChoice.truth.rawValue || cat == TruthOrDareChoice.dare.rawValue
            }
        }
        return !deck.isEmpty
    }

    private mutating func drawVisibleCard(player: Int?) {
        if let id = deck.draw() {
            phase = .card(itemID: id, player: player)
        } else {
            phase = .exhausted
        }
    }

    private mutating func spinRoulette() {
        if let id = deck.draw() {
            phase = .rouletteResult(itemID: id)
        } else {
            phase = .exhausted
        }
    }

    private mutating func advanceAfterCard(at now: Date) {
        clearPrivateText()
        switch definition.mechanic {
        case .daily:
            if deck.isEmpty { finish(at: now) } else { drawVisibleCard(player: nil) }
        case .roulette:
            spinRoulette()
        case .turnPrompts, .prediction, .truthOrDare:
            currentPlayer = 1 - currentPlayer
            phase = deckHasPlayableCards ? .handoff(to: currentPlayer) : .exhausted
        }
    }

    private mutating func finish(at now: Date) {
        if let since = runningSince { accumulatedSeconds += now.timeIntervalSince(since) }
        runningSince = nil
        isPaused = false
        clearPrivateText()
        phase = .finished
    }

    private mutating func clearPrivateText() {
        privateAnswer = nil
        privateGuess = nil
    }

    static func sanitize(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxAnswerLength))
    }
}

// MARK: - State restoration

/// What gets persisted when the app is backgrounded or terminated mid-session.
/// Private answers are never included. A prediction round in progress restarts from its handoff.
public struct SessionSnapshot: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var config: SessionConfig
    public var phase: SessionPhase
    public var deck: PromptDeck
    public var rng: SeededGenerator
    public var currentPlayer: Int
    public var completedItemIDs: [String]
    public var skippedItemIDs: [String]
    public var elapsedSeconds: TimeInterval
    public var savedAt: Date
}

extension GameSession {
    /// Captures resumable state. Returns nil for sessions that have not started or have finished.
    public func snapshot(at now: Date) -> SessionSnapshot? {
        var restoredDeck = deck
        var restoredPhase = phase
        switch phase {
        case .ready, .finished:
            return nil
        case .privateAnswer(let id, _), .answerHandoff(let id, _), .privateGuess(let id, _),
             .awaitingReveal(let id, _), .revealed(let id):
            // Put the card back and restart the round at the answerer's handoff.
            restoredDeck = PromptDeck(remaining: [id] + deck.remaining)
            restoredPhase = .handoff(to: currentPlayer)
        case .card(let id, .some):
            restoredDeck = PromptDeck(remaining: [id] + deck.remaining)
            restoredPhase = .handoff(to: currentPlayer)
        default:
            break
        }
        return SessionSnapshot(version: SessionSnapshot.currentVersion, config: config, phase: restoredPhase,
                               deck: restoredDeck, rng: rng, currentPlayer: currentPlayer,
                               completedItemIDs: completedItemIDs, skippedItemIDs: skippedItemIDs,
                               elapsedSeconds: elapsedSeconds(at: now), savedAt: now)
    }

    /// Restores a session paused, so players choose when to continue.
    /// Cards that no longer exist or are no longer unlocked (for example after a refund) are dropped.
    public init?(snapshot: SessionSnapshot, library: ContentLibrary, policy: EntitlementPolicy) {
        guard snapshot.version == SessionSnapshot.currentVersion else { return nil }
        self.init(config: snapshot.config, library: library, policy: policy)
        let valid: (String) -> Bool = { id in
            guard let item = library.item(id: id) else { return false }
            return policy.isUnlocked(item) && item.gameId == snapshot.config.gameID
        }
        self.deck = PromptDeck(remaining: snapshot.deck.remaining.filter(valid))
        self.rng = snapshot.rng
        self.currentPlayer = snapshot.currentPlayer == 1 ? 1 : 0
        self.completedItemIDs = snapshot.completedItemIDs
        self.skippedItemIDs = snapshot.skippedItemIDs
        self.accumulatedSeconds = max(0, snapshot.elapsedSeconds)
        switch snapshot.phase {
        case .card(let id, .none) where !valid(id),
             .rouletteResult(let id) where !valid(id):
            self.phase = deck.isEmpty ? .exhausted : (definition.mechanic == .roulette ? .rouletteIdle : .handoff(to: currentPlayer))
            if definition.mechanic == .daily { drawVisibleCardForRestore() }
        case .ready, .finished:
            return nil
        default:
            self.phase = snapshot.phase
        }
        self.isPaused = true
        self.runningSince = nil
    }

    private mutating func drawVisibleCardForRestore() {
        if let id = deck.draw() {
            phase = .card(itemID: id, player: nil)
        } else {
            phase = .exhausted
        }
    }
}
