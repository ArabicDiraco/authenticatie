import SwiftUI

@main
struct AuthenticatieApp: App {
    @State private var session = AuthSession()
    @State private var store = AccountStore()
    @State private var lock = AppLock()
    @State private var router = ApprovalRouter()
    @State private var euWallet = EUWallet()
    @State private var showingSplash = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Paints the whole screen edge to edge (behind the status bar and home
                // indicator), so no black band is ever visible around the content.
                Brand.groupedBackground
                    .ignoresSafeArea()

                Group {
                    if session.isSignedIn {
                        ZStack {
                            RootTabView()
                                .environment(store)

                            if lock.isLocked || scenePhase != .active {
                                LockView()
                                    .transition(.opacity)
                            }
                        }
                        .animation(Motion.standard, value: lock.isLocked)
                    } else {
                        OnboardingView()
                            .transition(.opacity)
                    }
                }
                .animation(Motion.screen, value: session.isSignedIn)
                // Every screen of the app is hidden while the screen is recorded or mirrored.
                .concealedWhenCaptured()

                if showingSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tint(Brand.interactive)
            .environment(session)
            .environment(lock)
            .environment(router)
            .environment(euWallet)
            // authentic://login/… from a service's "Log in with AUTHENTIC" button, or the
            // id.authic.org page's "Open in AUTHENTIC" link; openid4vp:// and
            // openid-credential-offer:// for the EU wallet. Shown once signed in and unlocked.
            .onOpenURL { url in _ = router.handle(url) }
            .task {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(Motion.screen) { showingSplash = false }
            }
            .onChange(of: session.isSignedIn) { _, signedIn in
                if signedIn { lock.markUnlocked() }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard session.isSignedIn else { return }
                switch phase {
                case .background:
                    lock.didEnterBackground()
                case .active:
                    lock.didBecomeActive()
                    Task { await session.revalidate() }
                default:
                    break
                }
            }
        }
    }
}
