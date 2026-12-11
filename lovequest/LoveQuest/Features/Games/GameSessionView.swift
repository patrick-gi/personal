import SwiftUI
import LoveQuestCore

/// Full-screen play surface. Renders whatever phase the engine is in.
struct GameSessionView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let initialSession: GameSession
    let openStore: () -> Void
    @State private var model: GameSessionViewModel?
    @State private var confirmExit = false

    init(session: GameSession, openStore: @escaping () -> Void) {
        self.initialSession = session
        self.openStore = openStore
    }

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    content(model)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .lqScreenBackground()
            .toolbar { toolbar }
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            if model == nil {
                let vm = GameSessionViewModel(session: initialSession, app: app)
                model = vm
                if case .ready = vm.phase { vm.send(.begin) }
                if !vm.isPaused { app.feedback.startAmbient() }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                model?.handleBackground()
                app.feedback.stopAmbient()
            } else if model?.isPaused == false, model?.summary == nil {
                app.feedback.startAmbient()
            }
        }
        .onChange(of: model?.isPaused) { _, paused in
            if paused == true || model?.summary != nil { app.feedback.stopAmbient() } else { app.feedback.startAmbient() }
        }
        .onChange(of: model?.summary != nil) { _, finished in
            if finished { app.feedback.stopAmbient() }
        }
        .onDisappear { app.feedback.stopAmbient() }
        .overlay {
            // Hide private answers in the app switcher and when the app is inactive.
            if scenePhase != .active, model?.showsPrivateContent == true {
                PrivacyCover()
            }
        }
        .confirmationDialog("End this session?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("End session") { model?.send(.end) }
            Button("Save and exit") {
                model?.handleBackground()
                dismiss()
            }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("Ending shows a summary. Saving lets you continue later from the home screen.")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Text(model?.definition.title ?? "")
                .font(.headline)
                .foregroundStyle(Theme.primaryText)
        }
        if let model, model.summary == nil {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    confirmExit = true
                } label: {
                    Label("Exit", systemImage: "xmark")
                }
                .accessibilityIdentifier("exitSession")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    model.send(model.isPaused ? .resume : .pause)
                } label: {
                    Label(model.isPaused ? "Resume" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill")
                }
                .disabled(model.phase == .ready)
                .accessibilityIdentifier("pauseSession")
            }
        }
    }

    @ViewBuilder
    private func content(_ model: GameSessionViewModel) -> some View {
        if let summary = model.summary {
            SessionSummaryView(summary: summary, model: model, onDone: { dismiss() })
        } else if model.isPaused {
            PausedView(onResume: { model.send(.resume) }, onEnd: { model.send(.end) })
        } else {
            ScrollView {
                VStack(spacing: 20) {
                    if model.isTimeUp {
                        Label("Your \(model.config.durationMinutes) minutes are up. Keep going or wrap up whenever you like.", systemImage: "clock")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                            .padding(12)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                    }
                    PhaseView(model: model, openStore: openStore, onEnd: { model.send(.end) })
                        .animation(reduceMotion ? nil : .spring(duration: 0.45), value: model.phase)
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct PhaseView: View {
    @Environment(AppModel.self) private var app
    let model: GameSessionViewModel
    let openStore: () -> Void
    let onEnd: () -> Void

    var body: some View {
        switch model.phase {
        case .ready:
            ProgressView()
        case .handoff(let player):
            HandoffView(title: "Pass to \(model.name(player))",
                        message: model.definition.mechanic == .prediction
                            ? "\(model.name(player)) answers this round privately."
                            : "It's \(model.name(player))'s turn.",
                        buttonTitle: "I'm \(model.name(player)), ready",
                        action: { model.send(.confirmHandoff) })
        case .choosingTruthOrDare(let player):
            TruthOrDareChoiceView(model: model, player: player)
        case .card(_, let player):
            if let item = model.currentItem {
                PromptCardView(item: item, playerName: player.map(model.name), mechanic: model.definition.mechanic,
                               isFavorite: app.isFavorite(item), onToggleFavorite: { app.toggleFavorite(item) },
                               onSwipeThreshold: { app.feedback.selection() },
                               onComplete: { model.send(.complete) }, onSkip: { model.send(.skip) })
                    .modifier(CardEntrance(id: item.id))
            }
        case .privateAnswer(_, let answerer):
            if let item = model.currentItem {
                PrivateEntryView(item: item, title: "\(model.name(answerer)), answer privately",
                                 hint: "Only you should see this screen. Your answer is hidden before you pass the device and is never saved.",
                                 placeholder: "Your answer", buttonTitle: "Hide and pass",
                                 onSubmit: { model.send(.submitAnswer($0)) }, onSkip: { model.send(.skip) })
            }
        case .answerHandoff(_, let predictor):
            HandoffView(title: "Pass to \(model.name(predictor))",
                        message: "The answer is hidden. \(model.name(predictor)), it's your turn to predict.",
                        buttonTitle: "I'm \(model.name(predictor)), ready",
                        action: { model.send(.confirmHandoff) })
        case .privateGuess(_, let predictor):
            if let item = model.currentItem {
                PrivateEntryView(item: item, title: "\(model.name(predictor)), what do you think they said?",
                                 hint: "Type your prediction. Nothing is revealed until you both agree.",
                                 placeholder: "Your prediction", buttonTitle: "Lock in prediction",
                                 onSubmit: { model.send(.submitGuess($0)) }, onSkip: { model.send(.skip) })
            }
        case .awaitingReveal(_, let confirmed):
            RevealGateView(model: model, confirmed: confirmed)
        case .revealed:
            RevealView(model: model)
        case .rouletteIdle:
            RouletteIdleView(onSpin: { model.send(.spin) })
        case .rouletteResult:
            if let item = model.currentItem {
                RouletteResultView(item: item, onAccept: { model.send(.complete) }, onSpinAgain: { model.send(.spin) })
                    .modifier(CardEntrance(id: item.id))
            }
        case .exhausted:
            ExhaustedView(onReshuffle: { model.send(.reshuffle) }, onEnd: onEnd, openStore: openStore,
                          hasLockedContent: app.library.items(for: model.definition.id).contains { !app.policy.isUnlocked($0) })
        case .finished:
            ProgressView()
        }
    }
}

// MARK: - Phase views

struct HandoffView: View {
    let title: String
    let message: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.system(size: 56))
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            Text(title)
                .font(.displayTitle)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.primaryText)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            Button(buttonTitle, action: action)
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("confirmHandoff")
        }
        .padding(.top, 40)
    }
}

/// A prompt card that flips in, can be swiped (right = done, left = skip) and hearted.
/// Buttons stay available for VoiceOver, Switch Control and anyone who prefers tapping.
struct PromptCardView: View {
    let item: ContentItem
    let playerName: String?
    let mechanic: GameMechanic
    let isFavorite: Bool
    let onToggleFavorite: () -> Void
    let onSwipeThreshold: () -> Void
    let onComplete: () -> Void
    let onSkip: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flip: Double = 90
    @State private var drag: CGSize = .zero
    @State private var pastThreshold = false
    private let threshold: CGFloat = 110

    var body: some View {
        VStack(spacing: 20) {
            card
                .rotation3DEffect(.degrees(reduceMotion ? 0 : flip), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .opacity(reduceMotion ? (flip == 90 ? 0 : 1) : 1)
                .offset(x: drag.width, y: reduceMotion ? 0 : drag.height * 0.15)
                .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag.width / 22)))
                .gesture(swipe)
                .onAppear {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.78)) { flip = 0 }
                }
                .accessibilityAction(named: "Done") { onComplete() }
                .accessibilityAction(named: "Skip") { onSkip() }
                .accessibilityAction(named: isFavorite ? "Remove from favorites" : "Save to favorites") { onToggleFavorite() }

            Button(mechanic == .daily ? "We did it" : "Next", action: onComplete)
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("nextCard")
            Button("Skip, no problem", action: onSkip)
                .buttonStyle(.lqSecondary)
                .accessibilityIdentifier("skipCard")
            Text(Self.swipeTip)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                drag = value.translation
                let past = abs(value.translation.width) > threshold
                if past != pastThreshold {
                    pastThreshold = past
                    if past { onSwipeThreshold() }
                }
            }
            .onEnded { value in
                let width = value.translation.width
                pastThreshold = false
                guard abs(width) > threshold else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { drag = .zero }
                    return
                }
                let exit: CGFloat = width > 0 ? 600 : -600
                withAnimation(.easeIn(duration: reduceMotion ? 0.1 : 0.22)) { drag = CGSize(width: exit, height: 0) }
                DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.1 : 0.22)) {
                    if width > 0 { onComplete() } else { onSkip() }
                }
            }
    }

    private var card: some View {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    if let playerName {
                        Text("\(playerName)'s card")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.highlight)
                    }
                    Spacer()
                    ComfortBadge(level: item.comfortLevel)
                    Button(action: onToggleFavorite) {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.title3)
                            .foregroundStyle(Theme.accent)
                            .frame(width: Theme.minimumTapTarget, height: Theme.minimumTapTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isFavorite ? "Remove from favorites" : "Save to favorites")
                    .accessibilityIdentifier("favoriteToggle")
                }
                if mechanic == .truthOrDare {
                    Text(item.category.capitalized)
                        .font(.headline)
                        .foregroundStyle(Theme.highlight)
                }
                Text(item.text)
                    .font(.cardTitle)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("promptText")
                Text(item.instructions)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                Label("About \(item.durationMinutes) min", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lqCard()
    }
}

struct ComfortBadge: View {
    let level: ComfortLevel

    var body: some View {
        Text(level.displayName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.midnight)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(level == .bold ? Theme.rose : Theme.gold, in: Capsule())
            .accessibilityLabel("Comfort level: \(level.displayName)")
    }
}

struct TruthOrDareChoiceView: View {
    let model: GameSessionViewModel
    let player: Int

    var body: some View {
        VStack(spacing: 20) {
            Text("\(model.name(player)), truth or dare?")
                .font(.displayTitle)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.primaryText)
            if case .noMoreCards(let choice)? = model.session.notice {
                Text("No \(choice.rawValue) cards left at this comfort level. Try the other one.")
                    .foregroundStyle(Theme.secondaryText)
            }
            HStack(spacing: 14) {
                ForEach(TruthOrDareChoice.allCases, id: \.self) { choice in
                    Button(choice.rawValue.capitalized) { model.send(.choose(choice)) }
                        .buttonStyle(.lqPrimary)
                        .disabled(model.session.remainingCount(for: choice) == 0)
                        .accessibilityIdentifier("choose_\(choice.rawValue)")
                }
            }
            Button("Pass this turn") { model.send(.skip) }
                .buttonStyle(.lqSecondary)
        }
        .padding(.top, 30)
    }
}

/// Private text entry. Not autocorrected (so the keyboard doesn't learn intimate words) and marked privacy-sensitive.
struct PrivateEntryView: View {
    let item: ContentItem
    let title: String
    let hint: String
    let placeholder: String
    let buttonTitle: String
    let onSubmit: (String) -> Void
    let onSkip: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.sectionTitle)
                .foregroundStyle(Theme.primaryText)
            Text(item.text)
                .font(.cardTitle)
                .foregroundStyle(Theme.primaryText)
                .lqCard()
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(2...5)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled()
                .privacySensitive()
                .focused($focused)
                .padding(14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent, lineWidth: 1))
                .accessibilityIdentifier("privateEntry")
            Text(hint)
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
            Button(buttonTitle) {
                let value = text
                text = ""
                focused = false
                onSubmit(value)
            }
            .buttonStyle(.lqPrimary)
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("submitPrivate")
            Button("Skip this question", action: onSkip)
                .buttonStyle(.lqSecondary)
        }
        .onAppear { focused = true }
    }
}

struct RevealGateView: View {
    let model: GameSessionViewModel
    let confirmed: Set<Int>

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "eye.slash")
                .font(.system(size: 48))
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            Text("Ready to reveal?")
                .font(.displayTitle)
                .foregroundStyle(Theme.primaryText)
            Text("Both answers stay hidden until you both agree. You can also skip without revealing.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            ForEach(0..<2, id: \.self) { player in
                let done = confirmed.contains(player)
                Button {
                    model.send(.confirmReveal(player: player))
                } label: {
                    Label(done ? "\(model.name(player)) agreed" : "\(model.name(player)): I agree to reveal",
                          systemImage: done ? "checkmark.circle.fill" : "circle")
                }
                .buttonStyle(.lqSecondary)
                .disabled(done)
                .accessibilityIdentifier("agreeReveal_\(player)")
            }
            Button("Skip without revealing") { model.send(.skip) }
                .buttonStyle(.lqSecondary)
        }
        .padding(.top, 20)
    }
}

struct RevealView: View {
    let model: GameSessionViewModel

    var body: some View {
        VStack(spacing: 18) {
            if let item = model.currentItem {
                Text(item.text)
                    .font(.cardTitle)
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
            }
            if let answers = model.session.revealedAnswers {
                AnswerCard(label: "\(model.name(model.session.currentPlayer)) said", text: answers.answer)
                AnswerCard(label: "\(model.name(model.session.otherPlayer)) predicted", text: answers.guess)
            }
            Text("Talk about it. Close or not, it's a chance to learn something new.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            Button("Next round") { model.send(.complete) }
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("nextCard")
        }
    }
}

private struct AnswerCard: View {
    let label: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.highlight)
            Text(text)
                .foregroundStyle(Theme.primaryText)
                .privacySensitive()
                .accessibilityIdentifier("revealedAnswer")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lqCard()
    }
}

struct RouletteIdleView: View {
    let onSpin: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "sparkles")
                .font(.system(size: 64))
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            Text("Spin for a date idea")
                .font(.displayTitle)
                .foregroundStyle(Theme.primaryText)
            Button("Spin", action: onSpin)
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("spin")
        }
        .padding(.top, 40)
    }
}

struct RouletteResultView: View {
    let item: ContentItem
    let onAccept: () -> Void
    let onSpinAgain: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text(DateIdeaCategory(rawValue: item.category)?.displayName ?? item.category)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.highlight)
                Text(item.text)
                    .font(.cardTitle)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityIdentifier("promptText")
                Label("About \(item.durationMinutes) min", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lqCard()
            Button("Let's do this one", action: onAccept)
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("nextCard")
            Button("Spin again", action: onSpinAgain)
                .buttonStyle(.lqSecondary)
                .accessibilityIdentifier("spin")
        }
    }
}

struct ExhaustedView: View {
    let onReshuffle: () -> Void
    let onEnd: () -> Void
    let openStore: () -> Void
    let hasLockedContent: Bool

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "rectangle.stack.badge.checkmark")
                .font(.system(size: 52))
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            Text("You've played every card")
                .font(.displayTitle)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.primaryText)
            Text("That's every card available with your current settings. You can shuffle and play again, raise the comfort level, or explore more cards in Premium.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            Button("Shuffle and play again", action: onReshuffle)
                .buttonStyle(.lqPrimary)
            Button("Finish session", action: onEnd)
                .buttonStyle(.lqSecondary)
            if hasLockedContent {
                Button("See Premium") {
                    onEnd()
                    openStore()
                }
                .buttonStyle(.lqSecondary)
            }
        }
        .padding(.top, 30)
    }
}

struct PausedView: View {
    let onResume: () -> Void
    let onEnd: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "pause.circle")
                .font(.system(size: 64))
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            Text("Paused")
                .font(.displayTitle)
                .foregroundStyle(Theme.primaryText)
            Text("Take all the time you need.")
                .foregroundStyle(Theme.secondaryText)
            Button("Resume", action: onResume)
                .buttonStyle(.lqPrimary)
                .accessibilityIdentifier("resumeSession")
            Button("End session", action: onEnd)
                .buttonStyle(.lqSecondary)
        }
        .padding(32)
    }
}

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Theme.heroGradient.ignoresSafeArea()
            Image(systemName: "heart.fill")
                .font(.system(size: 60))
                .foregroundStyle(Theme.rose)
        }
        .accessibilityHidden(true)
    }
}

extension PromptCardView {
    #if targetEnvironment(macCatalyst)
    static let swipeTip = "Tip: drag the card right when you've done it, left to skip."
    #else
    static let swipeTip = "Tip: swipe right when you've done it, left to skip."
    #endif
}
