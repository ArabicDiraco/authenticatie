#if DEBUG
import Foundation

/// Local stand-in for the backend, compiled into Debug builds only.
/// It sends no email: the code is printed to the Xcode console and shown on the code screen.
/// It applies the same rules the server should: codes expire after 10 minutes
/// and are invalidated after 5 wrong attempts.
actor DevelopmentEmailAuthService: EmailAuthService {
    private struct PendingCode {
        let code: String
        let expiresAt: Date
        var attempts = 0
    }

    private var pending: [String: PendingCode] = [:]

    func sendCode(to email: String, preferEmailContact: Bool) async throws {
        try await Task.sleep(for: .milliseconds(600))
        let digits = String(Int.random(in: 0...999_999))
        let code = String(repeating: "0", count: 6 - digits.count) + digits
        pending[email.lowercased()] = PendingCode(code: code, expiresAt: .now.addingTimeInterval(600))
        print("[AUTHENTIC DEV] Verification code for \(email): \(code)")
    }

    /// The stand-in has no server, so it can't check passkeys: it signs in without one and says so.
    func verify(email: String, code: String) async throws -> EmailVerification {
        .signedIn(try await verifyCode(email: email, code: code), passkeySetupRequired: false)
    }

    func signIn(with passkey: PasskeyAssertion, ticket: String) async throws -> AuthTokens {
        throw EmailAuthError.notConfigured
    }

    func signIn(withRecoveryCode code: String, ticket: String) async throws -> AuthTokens {
        throw EmailAuthError.notConfigured
    }

    func passkeyRegistrationOptions(accessToken: String) async throws -> PasskeyRegistrationChallenge {
        throw EmailAuthError.notConfigured
    }

    func registerPasskey(_ passkey: PasskeyRegistration, ceremonyId: String, accessToken: String) async throws {
        throw EmailAuthError.notConfigured
    }

    private func verifyCode(email: String, code: String) async throws -> AuthTokens {
        try await Task.sleep(for: .milliseconds(500))
        let key = email.lowercased()
        guard var entry = pending[key] else { throw EmailAuthError.codeExpired }
        guard entry.expiresAt > .now else {
            pending[key] = nil
            throw EmailAuthError.codeExpired
        }
        guard entry.code == code else {
            entry.attempts += 1
            if entry.attempts >= 5 {
                pending[key] = nil
                throw EmailAuthError.tooManyAttempts
            }
            pending[key] = entry
            throw EmailAuthError.invalidCode
        }
        pending[key] = nil
        return AuthTokens(accessToken: "dev-\(UUID().uuidString)",
                          refreshToken: "dev-\(UUID().uuidString)",
                          expiresAt: .now.addingTimeInterval(3600))
    }

    func refresh(_ refreshToken: String) async throws -> AuthTokens {
        AuthTokens(accessToken: "dev-\(UUID().uuidString)",
                   refreshToken: "dev-\(UUID().uuidString)",
                   expiresAt: .now.addingTimeInterval(3600))
    }

    func logout(accessToken: String) async throws {}

    func debugCode(for email: String) async -> String? {
        pending[email.lowercased()]?.code
    }
}
#endif
