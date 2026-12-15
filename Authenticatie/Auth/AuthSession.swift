import Foundation
import Observation

/// The signed-in user. Tokens are kept in the Keychain, so the user stays signed in across launches.
///
/// Access tokens live 10 minutes. `validAccessToken()` refreshes them shortly before expiry; every
/// refresh returns a new single-use refresh token, which is saved immediately. If the server
/// rejects the refresh (expired, revoked, or token reuse detected) the user is signed out.
@MainActor
@Observable
final class AuthSession {
    private struct Stored: Codable {
        let email: String
        let tokens: AuthTokens
    }

    private(set) var email: String?
    private(set) var tokens: AuthTokens?
    /// Set when the server ended the session, so the sign-in screen can explain why.
    private(set) var signedOutReason: String?
    let service: any EmailAuthService

    @ObservationIgnored private var refreshTask: Task<AuthTokens, Error>?

    var isSignedIn: Bool { email != nil }

    init(service: any EmailAuthService = AuthConfig.makeService()) {
        self.service = service
        if let data = KeychainStore.load(.session),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            email = stored.email
            tokens = stored.tokens
        }
    }

    func signIn(email: String, tokens: AuthTokens) {
        signedOutReason = nil
        self.email = email
        store(tokens)
        // The server binds approval keys to one session: this phone re-binds its key on first use.
        DeviceKeyStore.markUnbound()
    }

    /// Signs out here and tells the server to revoke the session (best effort).
    func signOut() {
        let accessToken = tokens?.accessToken
        clear()
        if let accessToken {
            let service = service
            Task { try? await service.logout(accessToken: accessToken) }
        }
    }

    /// An access token that is valid for at least `AuthConfig.refreshLeeway` seconds.
    /// Concurrent callers share a single refresh, so a refresh token is never used twice.
    func validAccessToken() async throws -> String {
        guard let tokens else { throw EmailAuthError.sessionExpired }
        if tokens.expiresAt.timeIntervalSinceNow > AuthConfig.refreshLeeway {
            return tokens.accessToken
        }
        return try await refresh().accessToken
    }

    /// Checks the session with the server, e.g. when the app returns to the foreground.
    /// A session that was revoked elsewhere (another device, support, reuse detection) ends here.
    func revalidate() async {
        guard isSignedIn else { return }
        _ = try? await refresh()
    }

    /// Sends an authenticated request; on 401 it refreshes once and retries.
    func authorizedData(for request: URLRequest, using urlSession: URLSession = PinnedSession.shared) async throws -> (Data, HTTPURLResponse) {
        func send(_ token: String) async throws -> (Data, HTTPURLResponse) {
            var authorized = request
            authorized.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await urlSession.data(for: authorized)
            guard let http = response as? HTTPURLResponse else { throw EmailAuthError.server }
            return (data, http)
        }

        let first = try await send(validAccessToken())
        guard first.1.statusCode == 401 else { return first }
        return try await send(refresh().accessToken)
    }

    // MARK: - Private

    private func refresh() async throws -> AuthTokens {
        if let refreshTask { return try await refreshTask.value }
        guard let current = tokens else { throw EmailAuthError.sessionExpired }

        let service = service
        let task = Task { try await service.refresh(current.refreshToken) }
        refreshTask = task
        defer { refreshTask = nil }

        do {
            let fresh = try await task.value
            store(fresh)
            return fresh
        } catch EmailAuthError.sessionExpired {
            clear()
            signedOutReason = EmailAuthError.sessionExpired.errorDescription
            throw EmailAuthError.sessionExpired
        }
        // Network errors leave the session in place; the next call tries again.
    }

    private func store(_ tokens: AuthTokens) {
        self.tokens = tokens
        if let email, let data = try? JSONEncoder().encode(Stored(email: email, tokens: tokens)) {
            KeychainStore.save(data, for: .session)
        }
    }

    private func clear() {
        refreshTask?.cancel()
        refreshTask = nil
        KeychainStore.delete(.session)
        DeviceKeyStore.markUnbound()
        email = nil
        tokens = nil
    }
}

enum EmailValidator {
    static func isValid(_ email: String) -> Bool {
        email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$"#, options: .regularExpression) != nil
    }
}
