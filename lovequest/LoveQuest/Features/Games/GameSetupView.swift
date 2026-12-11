import SwiftUI
import LoveQuestCore

/// Optional nicknames, duration, comfort level, turn order and (for roulette) date filters.
struct GameSetupView: View {
    @Environment(AppModel.self) private var app
    let game: GameID
    let openStore: () -> Void

    @State private var nicknameA = ""
    @State private var nicknameB = ""
    @State private var duration = 10
    @State private var comfort: ComfortLevel = .gentle
    @State private var firstPlayer = 0
    @State private var categories: Set<String> = []
    @State private var maxMinutes: Int? = nil
    @State private var presented: PresentedSession?
    @State private var loaded = false

    private var definition: GameDefinition { GameCatalog.definition(for: game) }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(definition.summary(for: app.profile.stage))
                        .foregroundStyle(Theme.secondaryText)
                    Text("Example: “\(definition.example)”")
                        .font(.subheadline.italic())
                        .foregroundStyle(Theme.secondaryText)
                }
                .padding(.vertical, 4)
            }

            if definition.usesTurns {
                Section("Players (optional)") {
                    TextField("Partner 1 nickname", text: $nicknameA)
                        .textContentType(.nickname)
                        .accessibilityIdentifier("nicknameA")
                    TextField("Partner 2 nickname", text: $nicknameB)
                        .textContentType(.nickname)
                        .accessibilityIdentifier("nicknameB")
                    Picker("Who goes first?", selection: $firstPlayer) {
                        Text(displayName(0)).tag(0)
                        Text(displayName(1)).tag(1)
                    }
                }
            }

            Section {
                Picker("Duration", selection: $duration) {
                    ForEach(SessionConfig.durationOptions, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("How long?")
            } footer: {
                Text("A gentle target. You can keep going or stop early.")
            }

            Section {
                Picker("Comfort level", selection: $comfort) {
                    ForEach(ComfortLevel.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("comfortPicker")
            } header: {
                Text("Comfort level")
            } footer: {
                Text(comfort.explanation + " Cards above this level never appear.")
            }

            if game == .dateNightRoulette {
                Section("Date filters") {
                    ForEach(DateIdeaCategory.allCases) { category in
                        Toggle(category.displayName, isOn: Binding(
                            get: { categories.contains(category.rawValue) },
                            set: { on in if on { categories.insert(category.rawValue) } else { categories.remove(category.rawValue) } }))
                    }
                    Picker("Time available", selection: $maxMinutes) {
                        Text("Any").tag(Int?.none)
                        Text("Up to 30 min").tag(Int?.some(30))
                        Text("Up to 45 min").tag(Int?.some(45))
                        Text("Up to 60 min").tag(Int?.some(60))
                    }
                }
            }

            Section {
                let available = availableCount
                Button("Start") { start() }
                    .buttonStyle(.lqPrimary)
                    .disabled(available == 0)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("startGame")
                Button("Play from different places") { startRemote() }
                    .buttonStyle(.lqSecondary)
                    .disabled(available == 0)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("startRemote")
                    .accessibilityHint("Invite your partner through Game Center. Needs internet on both phones.")
                Button("Play from different places with a code") { startRemote(withCode: true) }
                    .buttonStyle(.lqSecondary)
                    .disabled(available == 0)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("startRemoteCode")
                    .accessibilityHint("Shows a code. Your partner taps Join your partner with a code on their phone and types it.")
                if available == 0 {
                    Text("No unlocked cards match these settings. Try a higher comfort level, fewer filters, or see Premium.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                    Button("See Premium options", action: openStore)
                } else {
                    Text("\(available) cards available with these settings.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .lqScreenBackground()
        .navigationTitle(definition.title)
        .onAppear(perform: loadDefaults)
        .fullScreenCover(item: $presented) { item in
            GameSessionView(session: item.session, openStore: openStore)
        }
    }

    private func displayName(_ index: Int) -> String {
        let name = (index == 0 ? nicknameA : nicknameB).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Partner \(index + 1)" : name
    }

    private var filter: DeckFilter {
        DeckFilter(maxComfort: comfort, preferredGoals: app.profile.goals, categories: categories, maxDurationMinutes: maxMinutes,
                   stage: app.profile.stage)
    }

    private var availableCount: Int {
        app.library.items(for: game).filter { app.policy.isUnlocked($0) && filter.allows($0) }.count
    }

    private func loadDefaults() {
        guard !loaded else { return }
        loaded = true
        nicknameA = app.profile.nicknameA
        nicknameB = app.profile.nicknameB
        duration = app.profile.defaultDurationMinutes
        comfort = app.profile.defaultComfort
    }

    private func start() {
        app.updateProfile {
            $0.nicknameA = String(nicknameA.prefix(24))
            $0.nicknameB = String(nicknameB.prefix(24))
            $0.defaultDurationMinutes = duration
            $0.defaultComfort = comfort
        }
        let config = SessionConfig(gameID: game, nicknames: [nicknameA, nicknameB], durationMinutes: duration,
                                   filter: filter, firstPlayer: firstPlayer)
        presented = PresentedSession(session: app.makeSession(config: config))
    }

    /// Invite a partner on another phone. Your unlocked cards are used for both of you during the session.
    private func startRemote(withCode: Bool = false) {
        let config = SessionConfig(gameID: game, durationMinutes: duration, filter: filter, firstPlayer: 0)
        app.remote.startHosting(config: config, products: app.policy.ownedProducts,
                                localName: nicknameA.trimmingCharacters(in: .whitespaces), withCode: withCode)
    }
}
