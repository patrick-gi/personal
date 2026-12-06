import Foundation
import Observation
import LoveQuestCore

/// Bridges the pure `GameSession` state machine to SwiftUI, persistence and feedback.
@MainActor
@Observable
final class GameSessionViewModel {
    private(set) var session: GameSession
    private(set) var summary: SessionSummary?
    private let app: AppModel
    /// Time is read through a closure so tests can control it.
    private let now: () -> Date

    init(session: GameSession, app: AppModel, now: @escaping () -> Date = Date.init) {
        self.session = session
        self.app = app
        self.now = now
    }

    var phase: SessionPhase { session.phase }
    var config: SessionConfig { session.config }
    var definition: GameDefinition { session.definition }
    var currentItem: ContentItem? { session.currentItem }
    var isPaused: Bool { session.isPaused }
    var isTimeUp: Bool { session.isTimeUp(at: now()) }
    var completedCount: Int { session.completedItemIDs.count }

    func name(_ player: Int) -> String { config.name(of: player) }

    /// True while private text may be on screen; the view hides content when the app is backgrounded.
    var showsPrivateContent: Bool {
        switch phase {
        case .privateAnswer, .privateGuess, .revealed: return true
        default: return false
        }
    }

    func send(_ action: SessionAction) {
        let before = session.phase
        guard session.send(action, at: now()) else { return }
        if case .revealed = session.phase, case .confirmReveal = action {
            app.feedback.celebrate()
        } else if before != session.phase, [.complete, .skip, .spin, .confirmHandoff].contains(action) {
            app.feedback.cardAdvanced()
        }
        if case .finished = session.phase {
            summary = app.finish(session)
            app.feedback.celebrate()
        } else {
            app.persistActive(session)
        }
    }

    /// Called when the app leaves the foreground: pause and save so the session survives termination.
    func handleBackground() {
        if !session.isPaused, session.phase != .ready {
            _ = session.send(.pause, at: now())
        }
        if case .finished = session.phase { return }
        app.persistActive(session)
    }

    func saveReflection(_ text: String) {
        app.saveReflection(text, game: config.gameID)
    }
}
