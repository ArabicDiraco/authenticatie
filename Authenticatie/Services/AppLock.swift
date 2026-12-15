import Foundation
import LocalAuthentication
import Observation

/// Protects the codes behind Face ID / Touch ID / device passcode.
@Observable
final class AppLock {
    private static let enabledKey = "vergrendelingIngeschakeld"

    var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey) }
    }

    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    /// Set when the app (re)locks, so Face ID is offered once automatically
    /// and not again after the user cancels it.
    private var shouldPrompt: Bool

    init() {
        let enabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        isEnabled = enabled
        isLocked = enabled && AppLock.canAuthenticate
        shouldPrompt = isLocked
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
                               localizedReason: "Ontgrendel Authenticatié om je codes te bekijken.") { success, _ in
            DispatchQueue.main.async {
                self.isAuthenticating = false
                if success { self.isLocked = false }
            }
        }
    }
}
