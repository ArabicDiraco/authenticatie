import Foundation

/// A signed-in device (a server session), shown under Trusted Devices.
struct DeviceSession: Decodable, Identifiable, Hashable {
    let id: UUID
    let createdAt: Date
    let lastSeenAt: Date
    let userAgent: String?
    let ip: String?
    let current: Bool

    /// "iPhone · iOS 17.2" for this app's own user agent, otherwise a generic name.
    var displayName: String {
        guard let userAgent, userAgent.hasPrefix("AUTHENTIC/"),
              let lower = userAgent.firstIndex(of: "("), let upper = userAgent.lastIndex(of: ")"), lower < upper
        else { return "Unknown device" }
        return userAgent[userAgent.index(after: lower)..<upper]
            .split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: " · ")
    }

    var systemImage: String {
        let agent = userAgent ?? ""
        if agent.contains("iPad") { return "ipad" }
        if agent.contains("Mac") { return "laptopcomputer" }
        if agent.contains("iPhone") { return "iphone" }
        return "desktopcomputer"
    }
}

/// One entry of the user's security log (`GET /v1/me/activity`).
struct ActivityEvent: Decodable, Identifiable, Hashable {
    enum Category: String, CaseIterable, Identifiable {
        case all = "All", signIns = "Sign-ins", devices = "Devices", alerts = "Alerts"
        var id: String { rawValue }
    }

    let id: Int64
    let occurredAt: Date
    let action: String
    let ip: String?
    let currentSession: Bool

    var title: String {
        switch action {
        case "session.created": "Signed in"
        case "session.logout": "Signed out"
        case "session.revoked": "Device removed"
        case "security.refresh_token_reuse": "Suspicious session ended"
        case "auth.blocked_user_attempt": "Blocked sign-in attempt"
        default: action
        }
    }

    var systemImage: String {
        switch category {
        case .signIns: action == "session.logout" ? "rectangle.portrait.and.arrow.right" : "person.badge.key"
        case .devices: "iphone.slash"
        case .alerts, .all: "exclamationmark.shield"
        }
    }

    var category: Category {
        switch action {
        case "session.created", "session.logout": .signIns
        case "session.revoked": .devices
        default: .alerts
        }
    }

    var tone: IconTile.Tone { category == .alerts ? .danger : .neutral }
}

enum AccountSecurityError: LocalizedError {
    /// Debug build running against the on-device stand-in instead of a server.
    case offline

    var errorDescription: String? {
        "Devices and activity come from the AUTHENTIC server. Set AUTHENTIC_API_URL in the Xcode scheme to use a local server."
    }
}

/// Reads and changes the signed-in user's sessions and security log.
@MainActor
struct AccountSecurityAPI {
    let session: AuthSession
    var baseURL: URL? = AuthConfig.apiBaseURL

    func devices() async throws -> [DeviceSession] {
        try await get("v1/sessions")
    }

    func activity(limit: Int = 50) async throws -> [ActivityEvent] {
        try await get("v1/me/activity", query: [URLQueryItem(name: "limit", value: String(limit))])
    }

    /// Ends the session on the server. Removing the current device signs this app out.
    func revoke(_ device: DeviceSession) async throws {
        var request = try makeRequest("v1/sessions/\(device.id.uuidString)")
        request.httpMethod = "DELETE"
        let (_, response) = try await send(request)
        switch response.statusCode {
        case 204, 404: // 404: already ended, which is what the user wanted
            if device.current { session.signOut() }
        default:
            throw EmailAuthError.server
        }
    }

    // MARK: - Private

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let (data, response) = try await send(makeRequest(path, query: query))
        guard response.statusCode == 200 else { throw EmailAuthError.server }
        do {
            return try Self.decoder.decode(T.self, from: data)
        } catch {
            throw EmailAuthError.server
        }
    }

    private func makeRequest(_ path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        guard let baseURL else { throw AccountSecurityError.offline }
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        return request
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.authorizedData(for: request)
            if response.statusCode == 401 { throw EmailAuthError.sessionExpired }
            return (data, response)
        } catch is URLError {
            throw EmailAuthError.network
        }
    }

    /// The server sends ISO 8601 with up to 7 fractional digits; Foundation parses at most 3.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            if let date = AccountSecurityAPI.parseDate(raw) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(raw)"))
        }
        return decoder
    }()

    nonisolated static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: trimmed) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: trimmed)
    }
}
