import SwiftUI
import LoveQuestCore

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var confirmErase = false
    @State private var eraseError: String?
    @State private var reminderDenied = false
    @State private var goals: Set<RelationshipGoal> = []
    @State private var stage: RelationshipStage?

    var body: some View {
        let _ = app.dataVersion
        Form {
            Section {
                TextField("Partner 1 nickname", text: nicknameBinding(\.nicknameA))
                    .textContentType(.nickname)
                TextField("Partner 2 nickname", text: nicknameBinding(\.nicknameB))
                    .textContentType(.nickname)
            } header: {
                Text("Your names")
            } footer: {
                Text("Optional. Shown on the home screen and during games.")
            }

            Section("Sound & haptics") {
                Toggle("Sound effects", isOn: binding(\.soundEnabled))
                    .accessibilityHint("Off by default. Sounds only play when you tap.")
                Toggle("Ambient music", isOn: binding(\.ambientMusicEnabled))
                    .accessibilityHint("Off by default. A soft original loop that plays quietly during games.")
                Toggle("Haptics", isOn: binding(\.hapticsEnabled))
            }

            Section {
                Toggle("Daily reminder", isOn: Binding(
                    get: { app.profile.remindersEnabled },
                    set: { on in Task { reminderDenied = !(await app.setReminders(enabled: on)) } }))
                if app.profile.remindersEnabled {
                    DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Reminders")
            } footer: {
                Text(reminderDenied
                     ? "Notifications are turned off for LoveQuest. You can allow them in the Settings app."
                     : "A neutral nudge like “A little time together?”. Nothing personal ever appears on your lock screen.")
            }

            Section {
                StagePicker(stage: $stage)
                    .listRowBackground(Color.clear)
                    .onChange(of: stage) { _, newValue in app.updateProfile { $0.stage = newValue } }
            } header: {
                Text("Where are you together?")
            } footer: {
                Text("Shapes the featured game and which cards appear. Leave both unselected to see everything.")
            }

            Section {
                GoalPicker(goals: $goals)
                    .listRowBackground(Color.clear)
                    .onChange(of: goals) { _, newValue in app.updateProfile { $0.goals = newValue } }
                Picker("Default comfort level", selection: binding(\.defaultComfort)) {
                    ForEach(ComfortLevel.allCases) { Text($0.displayName).tag($0) }
                }
            } header: {
                Text("Preferences")
            } footer: {
                Text("Goals change which cards appear first. They are never used to rate your relationship.")
            }

            Section("Accessibility") {
                Text("LoveQuest follows your system settings for text size, VoiceOver, Reduce Motion and dark mode.")
                    .foregroundStyle(Theme.secondaryText)
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }

            Section("Privacy & safety") {
                NavigationLink("How your data is handled") { PrivacyInfoView() }
                NavigationLink("Playing safely") { SafetyInfoView() }
            }

            Section {
                Button("Erase local data", role: .destructive) { confirmErase = true }
                    .accessibilityIdentifier("eraseData")
            } footer: {
                Text("Deletes preferences, nicknames, progress, favorites, saved reflections and any paused session from this device. It does not delete your Apple purchase history; use Restore Purchases afterwards if needed.")
            }

            Section {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                Text("© HinovaIQ LLC. Reconnect. Reignite. Fall in Love Again.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .scrollContentBackground(.hidden)
        .lqScreenBackground()
        .navigationTitle("Settings")
        .onAppear {
            goals = app.profile.goals
            stage = app.profile.stage
        }
        .confirmationDialog("Erase all local data?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) {
                do { try app.eraseLocalData() } catch { eraseError = "Couldn't erase data. Please try again." }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone. Your purchases stay with your Apple Account.")
        }
        .alert("Erase failed", isPresented: Binding(get: { eraseError != nil }, set: { if !$0 { eraseError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(eraseError ?? "")
        }
    }

    private func binding<T>(_ keyPath: ReferenceWritableKeyPath<UserProfile, T>) -> Binding<T> {
        Binding(get: { app.profile[keyPath: keyPath] },
                set: { value in app.updateProfile { $0[keyPath: keyPath] = value } })
    }

    private func nicknameBinding(_ keyPath: ReferenceWritableKeyPath<UserProfile, String>) -> Binding<String> {
        Binding(get: { app.profile[keyPath: keyPath] },
                set: { value in app.updateProfile { $0[keyPath: keyPath] = String(value.prefix(24)) } })
    }

    private var reminderTime: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: app.profile.reminderHour, minute: app.profile.reminderMinute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            Task { await app.updateReminderTime(hour: c.hour ?? 19, minute: c.minute ?? 30) }
        })
    }
}

struct PrivacyInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                InfoBlock(title: "No account", text: "LoveQuest has no sign-up, login, email or password.")
                InfoBlock(title: "Stays on this device", text: "Preferences, progress, favorite prompts and saved reflections are stored only on this device, protected by iOS data protection and excluded from iCloud and computer backups. LoveQuest has no servers and sends nothing to us or anyone else.")
                InfoBlock(title: "Private answers aren't saved", text: "Answers typed in Know Your Partner are kept in memory only for the current round and cleared when you move on. They are never written to storage or logs.")
                InfoBlock(title: "No tracking", text: "No analytics, advertising or tracking tools of any kind.")
                InfoBlock(title: "Apple services", text: "Purchases and restores are processed by Apple through the App Store. Apple's privacy policy applies to those transactions. Reminders are local notifications scheduled on your device.")
                InfoBlock(title: "Shared devices", text: "Anyone who can unlock this device and open LoveQuest can see saved reflections. Hidden answers are hidden from your partner during play, not from someone with access to your unlocked device.")
            }
            .padding(20)
        }
        .lqScreenBackground()
        .navigationTitle("Privacy")
    }
}

struct SafetyInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                InfoBlock(title: "Mutual consent, always", text: "Only do activities you both want to do. Either partner can skip, pause or stop at any time, with no penalty and no explanation needed.")
                InfoBlock(title: "No scores", text: "LoveQuest never measures compatibility, loyalty or love. Milestones only celebrate time spent together.")
                InfoBlock(title: "Not a substitute for counseling", text: "LoveQuest is entertainment. It is not therapy and cannot help with abuse, coercion or crisis.")
                InfoBlock(title: "If you feel unsafe", text: "Please don't use joint exercises if you feel unsafe or pressured. Contact local emergency services or a qualified support organization in your area.")
            }
            .padding(20)
        }
        .lqScreenBackground()
        .navigationTitle("Playing safely")
    }
}

private struct InfoBlock: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.primaryText)
            Text(text)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lqCard()
        .accessibilityElement(children: .combine)
    }
}
