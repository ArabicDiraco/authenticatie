import SwiftUI

@main
struct AuthenticatieApp: App {
    @State private var store = AccountStore()
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environment(store)
                    .environment(lock)

                if lock.isLocked || scenePhase != .active {
                    LockView()
                        .environment(lock)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: lock.isLocked)
            .onChange(of: scenePhase, initial: true) { _, phase in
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
