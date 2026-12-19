import SwiftUI

/// Signed-in shell: Home, Authenticator and Profile, as in the design. Trusted devices, the
/// security log and the security settings live under Profile (and are linked from Home).
/// Built with the iOS 26 SDK this is the floating Liquid Glass tab bar. It always stays at full
/// size, as in a native app; on iOS 17–18 it is the classic tab bar.
struct RootTabView: View {
    enum Tab: Hashable { case home, authenticator, profile }

    @State private var selection: Tab = .home
    @Environment(ApprovalRouter.self) private var router
    @Environment(AppLock.self) private var lock

    /// A login request waits while the app is locked, so it can never appear over the lock screen.
    private var approval: Binding<LoginLink?> {
        Binding(
            get: { lock.isLocked ? nil : router.pending },
            set: { if $0 == nil { router.pending = nil } }
        )
    }

    private var walletLink: Binding<WalletLink?> {
        Binding(
            get: { lock.isLocked ? nil : router.pendingWallet },
            set: { if $0 == nil { router.pendingWallet = nil } }
        )
    }

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selection: $selection)
                .concealedWhenCaptured()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(Tab.home)
            ContentView()
                .concealedWhenCaptured()
                .tabItem { Label("Authenticator", systemImage: "checkmark.shield") }
                .tag(Tab.authenticator)
            ProfileView()
                .concealedWhenCaptured()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        .tint(Brand.interactive)
        .sheet(item: approval) { link in
            LoginApprovalFlow(link: link) { router.pending = nil }
                .interactiveDismissDisabled()
        }
        .sheet(item: walletLink) { link in
            WalletLinkFlow(link: link) { router.pendingWallet = nil }
        }
    }
}
