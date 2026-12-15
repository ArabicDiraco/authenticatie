import SwiftUI

/// Signed-in shell: five tabs. Built with the iOS 26 SDK this is the floating Liquid Glass tab bar,
/// which shrinks while scrolling; on iOS 17–18 it is the classic tab bar.
struct RootTabView: View {
    enum Tab: Hashable { case home, authenticator, approvals, devices, profile }

    @State private var selection: Tab = .home

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selection: $selection)
                .tabItem { Label("Home", systemImage: "house") }
                .tag(Tab.home)
            ContentView()
                .tabItem { Label("Authenticator", systemImage: "lock.shield") }
                .tag(Tab.authenticator)
            ApprovalsView()
                .tabItem { Label("Approvals", systemImage: "checkmark.circle") }
                .tag(Tab.approvals)
            DevicesView()
                .tabItem { Label("Devices", systemImage: "iphone") }
                .tag(Tab.devices)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        .tint(Brand.textPrimary)
        .minimizesTabBarOnScroll()
    }
}
