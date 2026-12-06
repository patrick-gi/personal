import SwiftUI
import LoveQuestCore

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var remote = app.remote
        Group {
            if app.profile.hasCompletedOnboarding {
                MainTabView()
            } else {
                OnboardingFlow()
            }
        }
        .fullScreenCover(isPresented: $remote.isPresented) {
            RemotePlayView()
        }
    }
}

struct MainTabView: View {
    enum Tab: Hashable { case home, journey, store, settings }
    @State private var selection: Tab = .home

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { HomeView(openStore: { selection = .store }) }
                .tabItem { Label("Play", systemImage: "heart.fill") }
                .tag(Tab.home)
            NavigationStack { JourneyView() }
                .tabItem { Label("Journey", systemImage: "map") }
                .tag(Tab.journey)
            NavigationStack { StoreView() }
                .tabItem { Label("Premium", systemImage: "sparkles") }
                .tag(Tab.store)
            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
    }
}
