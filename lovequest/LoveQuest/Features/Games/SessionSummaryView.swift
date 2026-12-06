import SwiftUI
import LoveQuestCore

/// Participation summary plus an optional reflection. No score, no rating.
struct SessionSummaryView: View {
    let summary: SessionSummary
    let model: GameSessionViewModel
    let onDone: () -> Void
    @State private var reflection = ""
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 10) {
                    Image(systemName: "heart.circle.fill")
                        .font(.system(size: 60))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Theme.burgundy, Theme.rose)
                        .accessibilityHidden(true)
                    Text("Thank you for playing")
                        .font(.displayTitle)
                        .foregroundStyle(Theme.primaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 14) {
                    StatTile(value: "\(summary.completedItemIDs.count)", label: summary.completedItemIDs.count == 1 ? "moment shared" : "moments shared")
                    StatTile(value: minutesText, label: "together")
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Optional reflection")
                        .font(.sectionTitle)
                        .foregroundStyle(Theme.primaryText)
                    Text("What do you want to remember from tonight? Only saved if you tap Save. Stored on this device only.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                    TextField("A moment, a feeling, a promise…", text: $reflection, axis: .vertical)
                        .lineLimit(3...8)
                        .privacySensitive()
                        .padding(14)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent, lineWidth: 1))
                        .disabled(saved)
                        .accessibilityIdentifier("reflectionField")
                    if saved {
                        Label("Saved to your Journey", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Theme.highlight)
                    } else {
                        Button("Save reflection") {
                            model.saveReflection(reflection)
                            saved = true
                        }
                        .buttonStyle(.lqSecondary)
                        .disabled(reflection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Button("Done", action: onDone)
                    .buttonStyle(.lqPrimary)
                    .accessibilityIdentifier("summaryDone")
            }
            .padding(24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private var minutesText: String {
        let minutes = max(1, Int((Double(summary.durationSeconds) / 60).rounded()))
        return "\(minutes) min"
    }
}

struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.title, design: .serif).weight(.bold))
                .foregroundStyle(Theme.primaryText)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .lqCard()
        .accessibilityElement(children: .combine)
    }
}
