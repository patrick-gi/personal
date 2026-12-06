import SwiftUI
import LoveQuestCore

/// Welcome → where are you together (optional) → optional goals → consent note. No account, email or password at any point.
struct OnboardingFlow: View {
    @Environment(AppModel.self) private var app
    @State private var step = 0
    @State private var goals: Set<RelationshipGoal> = []
    @State private var stage: RelationshipStage?

    var body: some View {
        Group {
            switch step {
            case 0: WelcomeStep(onStart: { step = 1 })
            case 1: StageStep(stage: $stage, onContinue: { step = 2 })
            case 2: GoalsStep(goals: $goals, onContinue: { step = 3 })
            default: ConsentStep(onFinish: { app.completeOnboarding(goals: goals, stage: stage) })
            }
        }
        .animation(.easeInOut, value: step)
        .lqScreenBackground()
    }
}

private struct WelcomeStep: View {
    let onStart: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Spacer(minLength: 40)
                Image(systemName: "heart.circle.fill")
                    .font(.system(size: 88))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Theme.burgundy, Theme.rose)
                    .accessibilityHidden(true)
                VStack(spacing: 10) {
                    Text("Hinova LoveQuest")
                        .font(.displayTitle)
                        .foregroundStyle(Theme.primaryText)
                    Text("Reconnect. Reignite. Fall in Love Again.")
                        .font(.title3.italic())
                        .foregroundStyle(Theme.secondaryText)
                    Text("Get closer to your crush.")
                        .font(.body.italic())
                        .foregroundStyle(Theme.secondaryText)
                }
                .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 14) {
                    FeatureRow(symbol: "person.2.fill", text: "Eleven games for two, played together on one device.")
                    FeatureRow(symbol: "airplane", text: "Works offline. No account, no sign-up.")
                    FeatureRow(symbol: "hand.raised.fill", text: "Every activity is optional. Skip anything, anytime.")
                    FeatureRow(symbol: "lock.fill", text: "Your answers stay on this device.")
                }
                .lqCard()
                Button("Start Playing", action: onStart)
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("startPlaying")
            }
            .padding(24)
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .frame(width: 28)
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StageStep: View {
    @Binding var stage: RelationshipStage?
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Where are you together?")
                    .font(.displayTitle)
                    .foregroundStyle(Theme.primaryText)
                Text("Optional. This picks the cards and games that fit you best. You can change it anytime in Settings.")
                    .foregroundStyle(Theme.secondaryText)
                StagePicker(stage: $stage)
                Button(stage == nil ? "Skip for now" : "Continue", action: onContinue)
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("stageContinue")
            }
            .padding(24)
        }
    }
}

/// Single-choice cards for the relationship stage. Tapping the selected card clears it. Reused in Settings.
struct StagePicker: View {
    @Binding var stage: RelationshipStage?

    var body: some View {
        VStack(spacing: 12) {
            ForEach(RelationshipStage.allCases) { option in
                let selected = stage == option
                Button {
                    stage = selected ? nil : option
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(option.displayName).font(.headline)
                            Text(option.explanation)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(minHeight: Theme.minimumTapTarget + 8)
                    .foregroundStyle(selected ? Theme.accentLabel : Theme.primaryText)
                    .background(selected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("stage_\(option.rawValue)")
            }
        }
    }
}

private struct GoalsStep: View {
    @Binding var goals: Set<RelationshipGoal>
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("What would you like more of?")
                    .font(.displayTitle)
                    .foregroundStyle(Theme.primaryText)
                Text("Optional. We'll show matching cards first. You can change this anytime in Settings.")
                    .foregroundStyle(Theme.secondaryText)
                GoalPicker(goals: $goals)
                Button(goals.isEmpty ? "Skip for now" : "Continue", action: onContinue)
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("goalsContinue")
            }
            .padding(24)
        }
    }
}

/// Toggle chips for relationship goals. Reused in Settings.
struct GoalPicker: View {
    @Binding var goals: Set<RelationshipGoal>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            ForEach(RelationshipGoal.allCases) { goal in
                let selected = goals.contains(goal)
                Button {
                    if selected { goals.remove(goal) } else { goals.insert(goal) }
                } label: {
                    HStack {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .accessibilityHidden(true)
                        Text(goal.displayName)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: Theme.minimumTapTarget + 8)
                    .foregroundStyle(selected ? Theme.accentLabel : Theme.primaryText)
                    .background(selected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

private struct ConsentStep: View {
    let onFinish: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Before you play")
                    .font(.displayTitle)
                    .foregroundStyle(Theme.primaryText)
                VStack(alignment: .leading, spacing: 14) {
                    Label("LoveQuest is for two people who both chose to play. It helps you get to know each other; it is not a way to make anyone feel something.", systemImage: "person.2")
                    Label("Play only what you both agree to. Either of you can skip, pause or stop at any time, with no penalty.", systemImage: "hand.raised")
                    Label("There are no scores. LoveQuest never rates your relationship.", systemImage: "heart")
                    Label("LoveQuest is entertainment, not counseling or therapy. If you feel unsafe or pressured, please stop and reach out to a qualified professional or local support service.", systemImage: "cross.case")
                }
                .foregroundStyle(Theme.secondaryText)
                .lqCard()
                Button("I understand, let's play", action: onFinish)
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("finishOnboarding")
            }
            .padding(24)
        }
    }
}
