import Foundation
import Observation

/// The signed-in user. The session is kept in the Keychain, so the user stays signed in across launches.
@Observable
final class AuthSession {
    private struct Stored: Codable {
        let email: String
        let tokens: AuthTokens
    }

    private(set) var email: String?
    private(set) var tokens: AuthTokens?
    let service: any EmailAuthService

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
        if let data = try? JSONEncoder().encode(Stored(email: email, tokens: tokens)) {
            KeychainStore.save(data, for: .session)
        }
        self.email = email
        self.tokens = tokens
    }

    func signOut() {
        KeychainStore.delete(.session)
        email = nil
        tokens = nil
    }
}

enum EmailValidator {
    static func isValid(_ email: String) -> Bool {
        email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$"#, options: .regularExpression) != nil
    }
}
