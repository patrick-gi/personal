import SwiftUI
import LoveQuestCore

/// Full-screen remote play: connecting, then the live session. Each person sees the same card;
/// turn steps show only on the device of the person whose turn it is.
struct RemotePlayView: View {
    @Environment(AppModel.self) private var app
    @State private var draft = ""
    @State private var replyDraft = ""
    @State private var codeDraft = ""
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
                        if isFinished || remote.remote == nil { remote.leave() } else { confirmLeave = true }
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
        case .enteringCode:
            StatusBlock(symbol: "number.circle", title: "Type your partner's code",
                        detail: "On their phone, they pick a game and tap Play from different places with a code. Type the 6 numbers they see.")
            TextField("6-digit code", text: $codeDraft)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.displayTitle)
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("codeField")
                .onChange(of: codeDraft) { _, value in
                    let digits = String(value.filter(\.isNumber).prefix(RemoteRoomCode.length))
                    if digits != value { codeDraft = digits }
                }
            Button("Join") { remote.join(code: codeDraft) }
                .buttonStyle(.lqPrimary)
                .disabled(RemoteRoomCode.normalize(codeDraft) == nil)
                .accessibilityIdentifier("codeJoin")
        case .matchingCode(let code):
            if remote.isHost {
                StatusBlock(symbol: "number.circle", title: "Your code",
                            detail: "Ask your partner to open LoveQuest, tap Join your partner with a code, and type this. The game starts when they join.")
                Text("\(code.prefix(3)) \(code.suffix(3))")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
                    .accessibilityLabel("Code \(code.map(String.init).joined(separator: " "))")
                    .accessibilityIdentifier("roomCode")
                waiting("Waiting for your partner to join…")
            } else {
                StatusBlock(symbol: "antenna.radiowaves.left.and.right", title: "Looking for your partner",
                            detail: "Using code \(code). Keep LoveQuest open on both phones.")
                waiting("Connecting…")
            }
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
            case .card(let id, let player):
                card(id)
                replies(r, turnOf: player)
                sharedCardButtons(roulette: session.definition.mechanic == .roulette)
            case .rouletteResult(let id):
                card(id)
                replies(r, turnOf: nil)
                sharedCardButtons(roulette: true)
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
                replies(r, turnOf: nil)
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

    /// Typed answers for the open card, shown on both phones, and a box to add one.
    @ViewBuilder private func replies(_ r: RemoteSession, turnOf player: Int?) -> some View {
        let me = r.localPlayer
        let partner = remote.partnerName
        if !r.replies.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(r.replies.enumerated()), id: \.offset) { _, reply in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reply.player == me ? "You" : partner)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(reply.player == me ? Theme.accent : Theme.secondaryText)
                        Text(reply.text)
                            .foregroundStyle(Theme.primaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: reply.player == me ? .trailing : .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .lqCard()
            .accessibilityIdentifier("remoteReplies")
        }
        if r.canReply {
            let prompt: String = {
                guard let player else { return "Type something to \(partner)" }
                return player == me ? "Your turn: type your answer" : "Reply to \(partner)"
            }()
            if let player, player != me, !r.replies.contains(where: { $0.player == player }) {
                Text("It's \(partner)'s turn. Their answer will show up here.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(prompt, text: $replyDraft, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .accessibilityIdentifier("replyField")
                    .onChange(of: replyDraft) { _, value in
                        if value.count > GameSession.maxAnswerLength { replyDraft = String(value.prefix(GameSession.maxAnswerLength)) }
                    }
                Button {
                    remote.reply(replyDraft)
                    replyDraft = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title)
                }
                .disabled(replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
                .accessibilityIdentifier("replySend")
            }
            Text("Shows on both phones for this card. Never saved.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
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
