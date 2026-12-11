import SwiftUI
import LoveQuestCore

/// Full-screen remote play: connecting, then the live session. Each person sees the same card;
/// turn steps show only on the device of the person whose turn it is.
struct RemotePlayView: View {
    @Environment(AppModel.self) private var app
    @State private var draft = ""
    @State private var confirmLeave = false

    private var remote: RemotePlayController { app.remote }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content
                }
                .padding(24)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .lqScreenBackground()
            .navigationTitle("Playing from afar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isFinished ? "Done" : "Leave") {
                        if isFinished { remote.leave() } else { confirmLeave = true }
                    }
                    .accessibilityIdentifier("remoteLeave")
                }
                if let session = remote.remote?.session, session.phase != .finished, session.phase != .ready {
                    ToolbarItem(placement: .primaryAction) {
                        Button(session.isPaused ? "Resume" : "Pause") {
                            remote.tap(session.isPaused ? .resume : .pause)
                        }
                    }
                }
            }
            .confirmationDialog("Leave this session?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Leave", role: .destructive) { remote.leave() }
            } message: {
                Text("It ends for both of you. Nothing you typed is saved.")
            }
        }
    }

    private var isFinished: Bool {
        if case .ended = remote.stage { return true }
        return remote.remote?.session.phase == .finished
    }

    @ViewBuilder private var content: some View {
        switch remote.stage {
        case .idle, .signingIn:
            StatusBlock(symbol: "person.crop.circle", title: "Signing in to Game Center…",
                        detail: "Game Center connects your two phones. LoveQuest has no server and stores nothing.")
        case .inviting:
            StatusBlock(symbol: "envelope", title: "Choose who to invite",
                        detail: "Pick your partner in Apple's invite screen. They need LoveQuest and Game Center too.")
        case .connecting:
            StatusBlock(symbol: "antenna.radiowaves.left.and.right", title: "Connecting…", detail: "This takes a few seconds.")
        case .waitingForStart:
            StatusBlock(symbol: "hourglass", title: "Connected with \(remote.partnerName)",
                        detail: "Waiting for them to start the game.")
        case .ended(let reason):
            if remote.remote == nil {
                StatusBlock(symbol: "exclamationmark.circle", title: "Couldn't start", detail: reason)
            } else {
                StatusBlock(symbol: "heart", title: "Session ended", detail: reason)
            }
            if let session = remote.remote?.session { ParticipationLine(session: session) }
            if remote.canRetry {
                Button("Try again") { remote.retry() }
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("remoteRetry")
            }
        case .playing:
            if let r = remote.remote { playing(r) }
        }
    }

    @ViewBuilder private func playing(_ r: RemoteSession) -> some View {
        let session = r.session
        let me = r.localPlayer
        let partner = remote.partnerName
        Text("\(session.definition.title) with \(partner)")
            .font(.sectionTitle)
            .foregroundStyle(Theme.primaryText)
        if session.isPaused {
            StatusBlock(symbol: "pause.circle", title: "Paused", detail: "Either of you can resume.")
        } else {
            switch session.phase {
            case .ready:
                if me == 0 {
                    Text(session.definition.summary).foregroundStyle(Theme.secondaryText)
                    Button("Begin") { remote.tap(.begin) }
                        .buttonStyle(.lqPrimary)
                        .accessibilityIdentifier("remoteBegin")
                } else {
                    waiting("Waiting for \(partner) to begin.")
                }
            case .handoff(let to):
                turnGate(isMine: to == me, partner: partner)
            case .choosingTruthOrDare(let player):
                if player == me {
                    HStack(spacing: 12) {
                        Button("Truth") { remote.tap(.choose(.truth)) }.buttonStyle(.lqPrimary)
                        Button("Dare") { remote.tap(.choose(.dare)) }.buttonStyle(.lqPrimary)
                    }
                    Button("Pass this turn") { remote.tap(.skip) }.buttonStyle(.lqSecondary)
                } else {
                    waiting("\(partner) is choosing truth or dare.")
                }
            case .card(let id, _), .rouletteResult(let id):
                card(id)
                sharedCardButtons(roulette: session.definition.mechanic == .roulette)
            case .privateAnswer(let id, let answerer):
                card(id)
                if answerer == me {
                    privateField(prompt: "Your answer (only you can see it)", action: .answerSubmitted)
                } else {
                    waiting("\(partner) is answering privately. Then you'll guess.")
                }
            case .answerHandoff(_, let to):
                turnGate(isMine: to == me, partner: partner, label: "Your turn to guess")
            case .privateGuess(let id, let predictor):
                card(id)
                if predictor == me {
                    privateField(prompt: "Your guess (only you can see it)", action: .guessSubmitted)
                } else {
                    waiting("\(partner) is guessing your answer.")
                }
            case .awaitingReveal(let id, let confirmed):
                card(id)
                if confirmed.contains(me) {
                    waiting("Waiting for \(partner) to reveal too.")
                } else {
                    Text("Both of you tap Reveal to show the answers on both phones.")
                        .foregroundStyle(Theme.secondaryText)
                    Button("Reveal") { remote.tap(.confirmReveal(player: me)) }
                        .buttonStyle(.lqPrimary)
                        .accessibilityIdentifier("remoteReveal")
                }
            case .revealed(let id):
                card(id)
                if let answers = r.revealedAnswers {
                    VStack(alignment: .leading, spacing: 10) {
                        LabeledContent("Answer", value: answers.answer)
                        LabeledContent("Guess", value: answers.guess)
                    }
                    .lqCard()
                } else {
                    waiting("Revealing…")
                }
                sharedCardButtons(roulette: false)
            case .rouletteIdle:
                Button("Spin") { remote.tap(.spin) }.buttonStyle(.lqPrimary)
            case .exhausted:
                StatusBlock(symbol: "sparkles", title: "You've played every card here",
                            detail: "Shuffle and go again, or end the session.")
                Button("Shuffle again") { remote.tap(.reshuffle) }.buttonStyle(.lqPrimary)
                Button("End session") { remote.tap(.end) }.buttonStyle(.lqSecondary)
            case .finished:
                StatusBlock(symbol: "heart.fill", title: "Nice time together", detail: "Thanks for playing.")
                ParticipationLine(session: session)
            }
        }
    }

    private func card(_ id: String) -> some View {
        Text(app.library.item(id: id)?.text ?? "")
            .font(.cardTitle)
            .foregroundStyle(Theme.primaryText)
            .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
            .lqCard()
            .accessibilityIdentifier("remoteCard")
    }

    @ViewBuilder private func sharedCardButtons(roulette: Bool) -> some View {
        Button(roulette ? "We'll do this one" : "Next") { remote.tap(.complete) }
            .buttonStyle(.lqPrimary)
            .accessibilityIdentifier("remoteNext")
        Button(roulette ? "Spin again" : "Skip") { remote.tap(roulette ? .spin : .skip) }
            .buttonStyle(.lqSecondary)
    }

    @ViewBuilder private func turnGate(isMine: Bool, partner: String, label: String = "Your turn") -> some View {
        if isMine {
            Text(label).font(.displayTitle).foregroundStyle(Theme.primaryText)
            Button("I'm ready") { remote.tap(.confirmHandoff) }
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("remoteReady")
        } else {
            waiting("It's \(partner)'s turn.")
        }
    }

    @ViewBuilder private func privateField(prompt: String, action: RemoteAction) -> some View {
        TextField(prompt, text: $draft, axis: .vertical)
            .lineLimit(2...5)
            .textFieldStyle(.roundedBorder)
            .onChange(of: draft) { _, value in
                if value.count > GameSession.maxAnswerLength { draft = String(value.prefix(GameSession.maxAnswerLength)) }
            }
        Text("It stays on your phone until you both tap Reveal. It's never saved.")
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
        Button("Lock it in") {
            remote.tap(action, text: draft)
            draft = ""
        }
        .buttonStyle(.lqPrimary)
        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        Button("Skip this card") { remote.tap(.skip) }.buttonStyle(.lqSecondary)
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(text).foregroundStyle(Theme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StatusBlock: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.largeTitle)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(title).font(.sectionTitle).foregroundStyle(Theme.primaryText)
            Text(detail).foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lqCard()
    }
}

private struct ParticipationLine: View {
    let session: GameSession

    var body: some View {
        let n = session.completedItemIDs.count
        Text("\(n) \(n == 1 ? "moment" : "moments") shared.")
            .foregroundStyle(Theme.secondaryText)
    }
}
