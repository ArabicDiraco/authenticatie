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
    case sessionExpired
    case accountBlocked

    var errorDescription: String? {
        switch self {
        case .invalidEmail: "Please enter a valid email address."
        case .invalidCode: "That code isn't right. Check the email and try again."
        case .codeExpired: "This code has expired. Tap “Resend it” for a new one."
        case .tooManyAttempts: "Too many attempts. Please wait a moment and try again."
        case .network: "No connection. Check your internet and try again."
        case .server: "Something went wrong on our side. Please try again."
        case .notConfigured: "The sign-in server isn't configured for this build."
        case .sessionExpired: "For your security you have been signed out. Please sign in again."
        case .accountBlocked: "This account is blocked. Please contact support."
        }
    }
}

/// Email one-time-code sign-in.
///
/// Backend contract (see README):
/// - `POST /v1/auth/email/start`  `{ email, preferEmailContact }` → 2xx
/// - `POST /v1/auth/email/verify` `{ email, code }` → `{ accessToken, refreshToken, expiresIn }`
/// - `POST /v1/auth/token/refresh` `{ refreshToken }` → new pair (the old refresh token is single-use)
/// - `POST /v1/auth/logout` with `Authorization: Bearer` → 204
/// Full reference: API_DOCUMENTATION.md
protocol EmailAuthService: Sendable {
    func sendCode(to email: String, preferEmailContact: Bool) async throws
    func verify(email: String, code: String) async throws -> AuthTokens
    /// Throws `.sessionExpired` when the server no longer accepts the refresh token.
    func refresh(_ refreshToken: String) async throws -> AuthTokens
    func logout(accessToken: String) async throws
    /// Development builds only: the code that was "sent", so it can be shown on screen.
    func debugCode(for email: String) async -> String?
}

extension EmailAuthService {
    func debugCode(for email: String) async -> String? { nil }
}

enum AuthConfig {
    /// Production API. Not deployed yet: until it is, Release builds get a network error on sign-in.
    static let productionBaseURL = URL(string: "https://api.authic.org")!

    /// Release builds always use production. Debug builds use the `AUTHENTIC_API_URL` environment
    /// variable from the Xcode scheme (e.g. `http://localhost:5088` for a local server), and the
    /// on-device `DevelopmentEmailAuthService` when it is not set.
    static var apiBaseURL: URL? {
        #if DEBUG
        if let value = ProcessInfo.processInfo.environment["AUTHENTIC_API_URL"], let url = URL(string: value) {
            return url
        }
        return nil
        #else
        return productionBaseURL
        #endif
    }

    /// Sent with sign-in requests so the Trusted Devices list can name this device,
    /// e.g. `AUTHENTIC/1.0 (iPhone; iOS 17.2)`. Contains no identifier.
    static let userAgent: String = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        // Hardware model ("iPhone15,2", "iPad13,4"); read via uname so this needs no main actor.
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        let device = ProcessInfo.processInfo.isiOSAppOnMac ? "Mac" : (machine.hasPrefix("iPad") ? "iPad" : "iPhone")
        return "AUTHENTIC/\(version) (\(device); iOS \(os.majorVersion).\(os.minorVersion))"
    }()

    static let codeLength = 6
    static let resendCooldown: TimeInterval = 30
    /// Refresh the access token when it has less than this left.
    static let refreshLeeway: TimeInterval = 60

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

    private struct RefreshRequest: Encodable {
        let refreshToken: String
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
        return try decodeTokens(data)
    }

    func refresh(_ refreshToken: String) async throws -> AuthTokens {
        // 400/401 on refresh means the session is gone (expired, revoked or token reuse detected).
        let data = try await post("v1/auth/token/refresh", body: RefreshRequest(refreshToken: refreshToken),
                                  badRequestError: .sessionExpired)
        return try decodeTokens(data)
    }

    func logout(accessToken: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "v1/auth/logout"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        _ = try? await urlSession.data(for: request) // best effort; local sign-out happens regardless
    }

    private func decodeTokens(_ data: Data) throws -> AuthTokens {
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
        request.setValue(AuthConfig.userAgent, forHTTPHeaderField: "User-Agent")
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
        case 403: throw EmailAuthError.accountBlocked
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

    func refresh(_ refreshToken: String) async throws -> AuthTokens {
        throw EmailAuthError.notConfigured
    }

    func logout(accessToken: String) async throws {}
}
