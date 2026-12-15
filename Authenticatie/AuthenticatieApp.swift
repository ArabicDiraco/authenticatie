import SwiftUI

@main
struct AuthenticatieApp: App {
    @State private var session = AuthSession()
    @State private var store = AccountStore()
    @State private var lock = AppLock()
    @State private var showingSplash = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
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

                if showingSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .tint(Brand.interactive)
            .environment(session)
            .environment(lock)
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
