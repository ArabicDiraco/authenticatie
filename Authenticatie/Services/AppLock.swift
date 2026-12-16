import Foundation
import LocalAuthentication
import Observation

/// Protects the codes behind Face ID / Touch ID / device passcode.
@Observable
final class AppLock {
    private static let enabledKey = "vergrendelingIngeschakeld"
    private static let autoLockKey = "autoLockSeconds"

    /// How long AUTHENTIC may stay in the background before Face ID is needed again.
    enum AutoLock: Int, CaseIterable, Identifiable {
        case immediately = 0
        case oneMinute = 60
        case fiveMinutes = 300

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .immediately: "Immediately"
            case .oneMinute: "After 1 Minute"
            case .fiveMinutes: "After 5 Minutes"
            }
        }
    }

    var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey) }
    }

    var autoLock: AutoLock {
        didSet { UserDefaults.standard.set(autoLock.rawValue, forKey: Self.autoLockKey) }
    }

    /// Monotonic time (nanoseconds, keeps counting while the phone sleeps) at which the app went
    /// to the background. Monotonic so that changing the clock in Settings can't skip the lock.
    private var backgroundedAt: UInt64?

    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    /// Set when the app (re)locks, so Face ID is offered once automatically
    /// and not again after the user cancels it.
    private var shouldPrompt: Bool

    init() {
        let enabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        isEnabled = enabled
        autoLock = AutoLock(rawValue: UserDefaults.standard.integer(forKey: Self.autoLockKey)) ?? .immediately
        let locked = enabled && AppLock.canAuthenticate
        isLocked = locked
        shouldPrompt = locked
    }

    static var canAuthenticate: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func lockIfEnabled() {
        if isEnabled && Self.canAuthenticate {
            isLocked = true
            shouldPrompt = true
        }
    }

    /// Scene went to the background.
    func didEnterBackground() {
        backgroundedAt = clock_gettime_nsec_np(CLOCK_MONOTONIC)
        if autoLock == .immediately { lockIfEnabled() }
    }

    /// Scene became active: lock if the auto-lock delay has passed, then offer Face ID.
    func didBecomeActive() {
        if let start = backgroundedAt {
            let elapsed = Double(clock_gettime_nsec_np(CLOCK_MONOTONIC) &- start) / 1_000_000_000
            if elapsed >= Double(autoLock.rawValue) { lockIfEnabled() }
        }
        backgroundedAt = nil
        promptIfNeeded()
    }

    /// Called right after sign-in: the user has just proven who they are.
    func markUnlocked() {
        isLocked = false
        shouldPrompt = false
    }

    func promptIfNeeded() {
        guard shouldPrompt else { return }
        shouldPrompt = false
        unlock()
    }

    func unlock() {
        guard isLocked, !isAuthenticating else { return }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode set on the device: nothing to protect with.
            isLocked = false
            return
        }

        isAuthenticating = true
        context.evaluatePolicy(.deviceOwnerAuthentication,
                               localizedReason: "Unlock AUTHENTIC to see your codes.") { success, _ in
            DispatchQueue.main.async {
                self.isAuthenticating = false
                if success { self.isLocked = false }
            }
        }
    }
}
