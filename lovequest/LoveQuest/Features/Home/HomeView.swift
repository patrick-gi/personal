import SwiftUI
import LoveQuestCore

/// A session ready to be shown full screen.
struct PresentedSession: Identifiable {
    let id = UUID()
    let session: GameSession
}

struct HomeView: View {
    @Environment(AppModel.self) private var app
    let openStore: () -> Void
    @State private var presented: PresentedSession?

    var body: some View {
        let featured = GameCatalog.definition(for: app.library.featuredGame(on: Date(), stage: app.profile.stage))
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if let snapshot = app.activeSnapshot {
                    ContinueSessionCard(snapshot: snapshot,
                                        onContinue: { if let s = app.resumeActiveSession() { presented = PresentedSession(session: s) } },
                                        onDiscard: { app.discardActiveSession() })
                }
                NavigationLink(value: featured.id) {
                    FeaturedGameCard(definition: featured, stage: app.profile.stage)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("featuredGame")

                Button {
                    app.remote.beginJoinWithCode()
                } label: {
                    Label("Join your partner with a code", systemImage: "number.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.lqSecondary)
                .accessibilityIdentifier("joinWithCode")
                .accessibilityHint("Your partner picks a game on their phone and gets a code. Type it here to play together from different places.")

                DailyChallengeCard()

                FavoritesPreview()

                Text("Game library")
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 14)], spacing: 14) {
                    ForEach(GameCatalog.all) { game in
                        NavigationLink(value: game.id) {
                            GameTile(definition: game, unlockedCount: unlockedCount(game.id), totalCount: app.library.items(for: game.id).count)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("game_\(game.id.rawValue)")
                    }
                }
            }
            .padding(20)
        }
        .lqScreenBackground()
        .navigationTitle("LoveQuest")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: GameID.self) { id in
            if id == .thirtyDays {
                ThirtyDaysView(openStore: openStore)
            } else {
                GameSetupView(game: id, openStore: openStore)
            }
        }
        .fullScreenCover(item: $presented) { item in
            GameSessionView(session: item.session, openStore: openStore)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(greeting)
                .font(.displayTitle)
                .foregroundStyle(Theme.primaryText)
            Text(app.lastPlayedNote ?? tagline)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("lastPlayed")
        }
        .accessibilityElement(children: .combine)
    }

    private var tagline: String {
        switch app.profile.stage {
        case .gettingCloser: return "Get to know each other a little more tonight."
        case .inLove, nil: return "Rediscover the love that brought you together."
        }
    }

    private var greeting: String {
        let a = app.profile.nicknameA.trimmingCharacters(in: .whitespaces)
        let b = app.profile.nicknameB.trimmingCharacters(in: .whitespaces)
        if !a.isEmpty && !b.isEmpty { return "Hello, \(a) & \(b)" }
        return "Hello, you two"
    }

    private func unlockedCount(_ game: GameID) -> Int {
        app.library.items(for: game).filter(app.policy.isUnlocked).count
    }
}

/// Up to three hearted prompts, so a favorite is one glance away. The full list lives in Journey.
private struct FavoritesPreview: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let favorites = app.favorites
        if !favorites.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Your favorites", systemImage: "heart.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.highlight)
                ForEach(favorites.prefix(3)) { item in
                    Text(item.text)
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if favorites.count > 3 {
                    Text("\(favorites.count - 3) more in Journey")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lqCard()
            .accessibilityElement(children: .combine)
        }
    }
}

private struct ContinueSessionCard: View {
    let snapshot: SessionSnapshot
    let onContinue: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        let def = GameCatalog.definition(for: snapshot.config.gameID)
        VStack(alignment: .leading, spacing: 12) {
            Label("Continue where you left off", systemImage: "play.circle.fill")
                .font(.headline)
                .foregroundStyle(Theme.highlight)
            Text(def.title)
                .font(.cardTitle)
                .foregroundStyle(Theme.primaryText)
            Text("\(snapshot.completedItemIDs.count) completed so far")
                .foregroundStyle(Theme.secondaryText)
            HStack {
                Button("Continue", action: onContinue)
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("continueSession")
                Button("Discard", role: .destructive, action: onDiscard)
                    .buttonStyle(.lqSecondary)
            }
        }
        .lqCard()
    }
}

private struct FeaturedGameCard: View {
    let definition: GameDefinition
    let stage: RelationshipStage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Featured today")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.gold)
            HStack(spacing: 12) {
                Image(systemName: definition.symbolName)
                    .font(.title)
                    .accessibilityHidden(true)
                Text(definition.title)
                    .font(.cardTitle)
            }
            Text("“\(definition.example)”")
                .italic()
            Text(definition.summary(for: stage))
                .font(.subheadline)
        }
        .foregroundStyle(Color(hex: BrandPalette.cream))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens game setup")
    }
}

private struct DailyChallengeCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let _ = app.dataVersion
        let progress = app.store.thirtyDayProgress()
        let unlocked = ThirtyDayProgress.unlockedDays(library: app.library, policy: app.policy)
        let day = progress.suggestedDay(unlockedDays: unlocked)
        let item = day.flatMap { d in app.library.dailyActivities.first { $0.dayNumber == d } }
        NavigationLink(value: GameID.thirtyDays) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Daily challenge", systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(Theme.highlight)
                if let item {
                    Text(item.text)
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                } else if progress.isComplete {
                    Text("You finished all 30 days. Revisit any day you like.")
                        .foregroundStyle(Theme.primaryText)
                } else {
                    Text("You've finished every free day. Unlock the full 30 Days of Love to keep going.")
                        .foregroundStyle(Theme.primaryText)
                }
                Text("\(progress.completedDays.count) of 30 days completed")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lqCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dailyChallenge")
    }
}

struct GameTile: View {
    let definition: GameDefinition
    let unlockedCount: Int
    let totalCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: definition.symbolName)
                .font(.title2)
                .foregroundStyle(Theme.highlight)
                .accessibilityHidden(true)
            title
            Spacer(minLength: 0)
            Text(unlockedCount == totalCount ? "\(totalCount) cards" : "\(unlockedCount) of \(totalCount) cards unlocked")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .lqCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var title: some View {
        #if targetEnvironment(macCatalyst)
        // On Mac a three-line title inside the grid sometimes drew blurred; two lines that shrink to fit draw reliably.
        Text(definition.title)
            .font(.headline)
            .foregroundStyle(Theme.primaryText)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
        #else
        Text(definition.title)
            .font(.headline)
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }
}
