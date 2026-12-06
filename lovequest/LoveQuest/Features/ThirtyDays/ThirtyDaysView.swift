import SwiftUI
import LoveQuestCore

/// 30 Days of Love: open any unlocked day, in any order. No streaks, no penalties for missed days.
struct ThirtyDaysView: View {
    @Environment(AppModel.self) private var app
    let openStore: () -> Void
    @State private var presented: PresentedSession?

    var body: some View {
        let _ = app.dataVersion
        let progress = app.store.thirtyDayProgress()
        let unlocked = ThirtyDayProgress.unlockedDays(library: app.library, policy: app.policy)
        let suggested = progress.suggestedDay(unlockedDays: unlocked)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("One small activity a day, whenever it suits you. Missed a day? Just pick up where you like.")
                    .foregroundStyle(Theme.secondaryText)
                ProgressView(value: Double(progress.completedDays.count), total: 30) {
                    Text("\(progress.completedDays.count) of 30 days completed")
                        .font(.subheadline)
                        .foregroundStyle(Theme.primaryText)
                }
                .tint(Theme.accent)

                if let day = suggested, let item = activity(day) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Up next")
                            .font(.headline)
                            .foregroundStyle(Theme.highlight)
                        Text(item.text)
                            .font(.cardTitle)
                            .foregroundStyle(Theme.primaryText)
                        Button("Start Day \(day)") { start(items: [item.id]) }
                            .buttonStyle(.lqPrimary)
                            .accessibilityIdentifier("startSuggestedDay")
                    }
                    .lqCard()
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                    ForEach(1...30, id: \.self) { day in
                        DayCell(day: day, done: progress.completedDays.contains(day), locked: !unlocked.contains(day)) {
                            if unlocked.contains(day), let item = activity(day) { start(items: [item.id]) } else { openStore() }
                        }
                    }
                }

                let bonus = app.library.items(for: .thirtyDays).filter { $0.dayNumber == nil && app.policy.isUnlocked($0) }
                if !bonus.isEmpty {
                    Button("Anytime bonus activity") { start(items: bonus.map(\.id).shuffled()) }
                        .buttonStyle(.lqSecondary)
                }

                if unlocked.count < 30 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Days 1 to 10 are free. Unlock all 30 days and 20 bonus activities with the 30 Days of Love pack or the All-Access Bundle.")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                        Button("See Premium", action: openStore)
                    }
                }
            }
            .padding(20)
        }
        .lqScreenBackground()
        .navigationTitle("30 Days of Love")
        .fullScreenCover(item: $presented) { item in
            GameSessionView(session: item.session, openStore: openStore)
        }
    }

    private func activity(_ day: Int) -> ContentItem? {
        app.library.dailyActivities.first { $0.dayNumber == day }
    }

    private func start(items: [String]) {
        let config = SessionConfig(gameID: .thirtyDays, durationMinutes: 10,
                                   filter: DeckFilter(maxComfort: .bold, itemIDs: Array(items.prefix(1))))
        presented = PresentedSession(session: app.makeSession(config: config))
    }
}

private struct DayCell: View {
    let day: Int
    let done: Bool
    let locked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(done ? Theme.accent : Theme.card)
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Theme.rose.opacity(0.6), lineWidth: 1)
                if locked {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    Text("\(day)")
                        .font(.headline)
                        .foregroundStyle(done ? Theme.accentLabel : Theme.primaryText)
                }
            }
            .frame(minHeight: Theme.minimumTapTarget + 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked ? "Day \(day), locked" : (done ? "Day \(day), completed" : "Day \(day)"))
        .accessibilityHint(locked ? "Opens Premium" : "Starts this day's activity")
    }
}
