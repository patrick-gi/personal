import SwiftUI
import LoveQuestCore

/// Local milestones, 30-day progress and saved reflections. Celebrates participation only.
struct JourneyView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let _ = app.dataVersion
        let stats = app.store.journeyStats()
        let milestones = Milestones.evaluate(stats)
        let reflections = app.store.reflections()
        List {
            Section {
                HStack(spacing: 12) {
                    StatTile(value: "\(stats.sessionsPlayed)", label: "sessions")
                    StatTile(value: "\(stats.activitiesCompleted)", label: "moments")
                    StatTile(value: "\(stats.thirtyDaysCompleted)/30", label: "daily")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section("Milestones") {
                ForEach(milestones) { m in
                    HStack(spacing: 14) {
                        Image(systemName: m.symbolName)
                            .font(.title3)
                            .frame(width: 32)
                            .foregroundStyle(m.isAchieved ? Theme.highlight : Theme.secondaryText)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.title)
                                .font(.headline)
                                .foregroundStyle(Theme.primaryText)
                            Text(m.detail)
                                .font(.footnote)
                                .foregroundStyle(Theme.secondaryText)
                            if !m.isAchieved {
                                ProgressView(value: m.fraction)
                                    .tint(Theme.accent)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(m.isAchieved ? "Achieved" : "\(m.progress) of \(m.target)")
                }
            }

            Section {
                let favorites = app.favorites
                if favorites.isEmpty {
                    Text("Tap the heart on any card to keep it here.")
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    ForEach(favorites) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text)
                                .foregroundStyle(Theme.primaryText)
                            Text(GameCatalog.definition(for: item.gameId).title)
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { app.toggleFavorite(favorites[index]) }
                    }
                }
            } header: {
                Text("Favorite prompts")
            } footer: {
                Text("Stored only on this device. Swipe to remove.")
            }

            Section {
                if reflections.isEmpty {
                    Text("Reflections you choose to save after a session appear here.")
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    ForEach(reflections) { r in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(r.text)
                                .foregroundStyle(Theme.primaryText)
                                .privacySensitive()
                            Text("\(r.gameID.map { GameCatalog.definition(for: $0).title } ?? "") · \(r.createdAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { app.deleteReflection(reflections[index]) }
                    }
                }
            } header: {
                Text("Saved reflections")
            } footer: {
                Text("Stored only on this device. Swipe to delete.")
            }
        }
        .scrollContentBackground(.hidden)
        .lqScreenBackground()
        .navigationTitle("Our Journey")
    }
}
