import Foundation

/// Tokens issued by the backend after a successful email verification.
struct AuthTokens: Codable, Hashable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
}

enum EmailAuthError: LocalizedError, Equatable {
    case invalidEmail
    case invalidCode
    case codeExpired
    case tooManyAttempts
    case network
    case server
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .invalidEmail: "Please enter a valid email address."
        case .invalidCode: "That code isn't right. Check the email and try again."
        case .codeExpired: "This code has expired. Tap “Resend it” for a new one."
        case .tooManyAttempts: "Too many attempts. Please wait a moment and try again."
        case .network: "No connection. Check your internet and try again."
        case .server: "Something went wrong on our side. Please try again."
        case .notConfigured: "The sign-in server isn't configured for this build."
        }
    }
}

/// Email one-time-code sign-in.
///
/// Backend contract (see README):
/// - `POST /v1/auth/email/start`  `{ email, preferEmailContact }` → 2xx
/// - `POST /v1/auth/email/verify` `{ email, code }` → `{ accessToken, refreshToken, expiresIn }`
protocol EmailAuthService: Sendable {
    func sendCode(to email: String, preferEmailContact: Bool) async throws
    func verify(email: String, code: String) async throws -> AuthTokens
    /// Development builds only: the code that was "sent", so it can be shown on screen.
    func debugCode(for email: String) async -> String?
}

extension EmailAuthService {
    func debugCode(for email: String) async -> String? { nil }
}

enum AuthConfig {
    /// Base URL of the authentication API, e.g. `URL(string: "https://auth.example.com")`.
    /// While this is `nil`, Debug builds use `DevelopmentEmailAuthService`
    /// and Release builds refuse to sign in.
    static let apiBaseURL: URL? = nil

    static let codeLength = 6
    static let resendCooldown: TimeInterval = 30

    static func makeService() -> any EmailAuthService {
        if let apiBaseURL {
            return APIEmailAuthService(baseURL: apiBaseURL)
        }
        #if DEBUG
        return DevelopmentEmailAuthService()
        #else
        return UnconfiguredEmailAuthService()
        #endif
    }
}

// MARK: - Real backend

struct APIEmailAuthService: EmailAuthService {
    let baseURL: URL
    var urlSession: URLSession = .shared

    private struct StartRequest: Encodable {
        let email: String
        let preferEmailContact: Bool
    }

    private struct VerifyRequest: Encodable {
        let email: String
        let code: String
    }

    private struct TokenResponse: Decodable {
        let accessToken: String
        let refreshToken: String
        let expiresIn: TimeInterval
    }

    func sendCode(to email: String, preferEmailContact: Bool) async throws {
        _ = try await post("v1/auth/email/start",
                           body: StartRequest(email: email, preferEmailContact: preferEmailContact),
                           badRequestError: .invalidEmail)
    }

    func verify(email: String, code: String) async throws -> AuthTokens {
        let data = try await post("v1/auth/email/verify",
                                  body: VerifyRequest(email: email, code: code),
                                  badRequestError: .invalidCode)
        guard let response = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            throw EmailAuthError.server
        }
        return AuthTokens(accessToken: response.accessToken,
                          refreshToken: response.refreshToken,
                          expiresAt: .now.addingTimeInterval(response.expiresIn))
    }

    private func post<Body: Encodable>(_ path: String, body: Body, badRequestError: EmailAuthError) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)
        request.timeoutInterval = 20

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw EmailAuthError.network
        }

        guard let http = response as? HTTPURLResponse else { throw EmailAuthError.server }
        switch http.statusCode {
        case 200..<300: return data
        case 400, 401, 422: throw badRequestError
        case 410: throw EmailAuthError.codeExpired
        case 429: throw EmailAuthError.tooManyAttempts
        default: throw EmailAuthError.server
        }
    }
}

// MARK: - Release build without a server

struct UnconfiguredEmailAuthService: EmailAuthService {
    func sendCode(to email: String, preferEmailContact: Bool) async throws {
        throw EmailAuthError.notConfigured
    }

    func verify(email: String, code: String) async throws -> AuthTokens {
        throw EmailAuthError.notConfigured
    }
}
