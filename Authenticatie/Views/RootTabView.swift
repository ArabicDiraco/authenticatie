import SwiftUI

/// Signed-in shell: Home, Authenticator and Profile, as in the design. Trusted devices, the
/// security log and the security settings live under Profile (and are linked from Home).
/// Built with the iOS 26 SDK this is the floating Liquid Glass tab bar, which shrinks while
/// scrolling; on iOS 17–18 it is the classic tab bar.
struct RootTabView: View {
    enum Tab: Hashable { case home, authenticator, profile }

    @State private var selection: Tab = .home

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selection: $selection)
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(Tab.home)
            ContentView()
                .tabItem { Label("Authenticator", systemImage: "checkmark.shield") }
                .tag(Tab.authenticator)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        .tint(Brand.primary)
        .minimizesTabBarOnScroll()
    }
}
