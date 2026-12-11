import SwiftUI
import LoveQuestCore

@main
struct LoveQuestApp: App {
    @State private var launch: Result<AppModel, Error>

    init() {
        _launch = State(initialValue: Result { try AppModel.live() })
    }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .success(let model):
                RootView()
                    .environment(model)
                    .task {
                        if !ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                            model.remote.listenForInvites()
                        }
                        await model.purchases.start()
                    }
                    .tint(Theme.accent)
                    .macWindowSize()
            case .failure(let error):
                LaunchErrorView(error: error)
            }
        }
    }
}

/// Shown only if bundled content or the local database cannot be opened.
struct LaunchErrorView: View {
    let error: Error

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.heart")
                .font(.system(size: 48))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("LoveQuest couldn't start")
                .font(.sectionTitle)
                .foregroundStyle(Theme.primaryText)
            Text("Please restart the app. If this keeps happening, reinstalling will fix it. Purchases can be restored afterwards.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .lqScreenBackground()
    }
}
