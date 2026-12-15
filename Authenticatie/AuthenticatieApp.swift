import SwiftUI

@main
struct AuthenticatieApp: App {
    @State private var session = AuthSession()
    @State private var store = AccountStore()
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if session.isSignedIn {
                    ZStack {
                        ContentView()
                            .environment(store)

                        if lock.isLocked || scenePhase != .active {
                            LockView()
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: lock.isLocked)
                } else {
                    OnboardingView()
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: session.isSignedIn)
            .environment(session)
            .environment(lock)
            .onChange(of: session.isSignedIn) { _, signedIn in
                if signedIn { lock.markUnlocked() }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard session.isSignedIn else { return }
                switch phase {
                case .background:
                    lock.lockIfEnabled()
                case .active:
                    lock.promptIfNeeded()
                default:
                    break
                }
            }
        }
    }
}
