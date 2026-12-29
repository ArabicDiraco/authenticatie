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
        userAgentParts.isEmpty ? "Unknown device" : userAgentParts.joined(separator: " · ")
    }

    /// "iPhone"
    var model: String { userAgentParts.first ?? "Unknown device" }

    /// "iOS 17.2", when the device reported it.
    var system: String? { userAgentParts.count > 1 ? userAgentParts[1] : nil }

    /// The parts between the brackets of "AUTHENTIC/1.0 (iPhone; iOS 17.2)".
    private var userAgentParts: [String] {
        guard let userAgent, userAgent.hasPrefix("AUTHENTIC/"),
              let lower = userAgent.firstIndex(of: "("), let upper = userAgent.lastIndex(of: ")"), lower < upper
        else { return [] }
        return userAgent[userAgent.index(after: lower)..<upper]
            .split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var systemImage: String {
        let agent = userAgent ?? ""
        if agent.contains("iPad") { return "ipad" }
        if agent.contains("Mac") { return "laptopcomputer" }
        if agent.contains("iPhone") { return "iphone" }
        return "desktopcomputer"
    }
}

/// Government status (`GET /v1/gov/me`). Only accounts with it can use Gov Connect.
struct GovStatus: Decodable, Hashable {
    let status: String
    /// Shown as "IRP-ID: …" on the Gov Connect screen.
    let irpId: String
    /// From the profile; nil when the user has not set one.
    let firstName: String?
    let grantedAt: Date
}

/// One entry of the user's security log (`GET /v1/me/activity`).
struct ActivityEvent: Decodable, Identifiable, Hashable {
    enum Category: String, CaseIterable, Identifiable {
        case all = "All", signIns = "Logins", devices = "Devices", alerts = "Alerts"
        var id: String { rawValue }
    }

    let id: Int64
    let occurredAt: Date
    let action: String
    let ip: String?
    let currentSession: Bool
    /// The service a login approval was for ("Diro"), when there is one.
    var service: String? = nil

    /// Where it happened: the service, this device, or the IP address the server saw.
    var origin: String {
        if let service, !service.isEmpty { return service }
        return currentSession ? "This device" : (ip ?? "Unknown device")
    }

    /// One line for the Home card: "Signed in · This device", "Approved sign-in · Diro".
    var summary: String { "\(title) · \(origin)" }

    /// Outcome tag in the security log.
    var outcome: (text: String, tone: StatusTag.Tone) {
        switch action {
        case "session.created": ("Success", .success)
        case "session.logout": ("Signed out", .neutral)
        case "session.revoked": ("Removed", .neutral)
        case "login.approved": ("Approved", .success)
        case "login.rejected": ("Denied", .danger)
        case "device_key.registered": ("Added", .success)
        case "device_key.revoked": ("Removed", .neutral)
        case "sessions.revoked_all": ("Signed out", .neutral)
        case "profile.updated", "consent.changed": ("Changed", .neutral)
        case "data.exported": ("Downloaded", .neutral)
        case "passkey.created": ("Added", .success)
        case "recovery_codes.created": ("Created", .success)
        case "auth.recovery.used": ("Used", .danger)
        case "passkey.removed": ("Removed", .neutral)
        case "deletion.requested": ("Scheduled", .danger)
        case "deletion.cancelled": ("Cancelled", .success)
        default: ("Blocked", .danger)
        }
    }

    var title: String {
        switch action {
        case "session.created": "Signed in"
        case "session.logout": "Signed out"
        case "session.revoked": "Device removed"
        case "security.refresh_token_reuse": "Suspicious session ended"
        case "auth.blocked_user_attempt": "Blocked sign-in attempt"
        case "login.approved": "Approved sign-in"
        case "login.rejected": "Denied sign-in"
        case "device_key.registered": "Approval key added"
        case "device_key.revoked": "Approval key removed"
        case "sessions.revoked_all": "Other devices signed out"
        case "profile.updated": "Personal details changed"
        case "consent.changed": "Privacy choice changed"
        case "data.exported": "Data downloaded"
        case "passkey.created": "Passkey added"
        case "recovery_codes.created": "New recovery codes made"
        case "auth.recovery.used": "Signed in with a recovery code"
        case "passkey.removed": "Passkey removed"
        case "deletion.requested": "Account deletion requested"
        case "deletion.cancelled": "Account deletion cancelled"
        default: action
        }
    }

    var systemImage: String {
        switch category {
        case .signIns:
            switch action {
            case "session.logout": "rectangle.portrait.and.arrow.right"
            case "login.approved": "qrcode"
            case "login.rejected": "hand.raised"
            default: "person.badge.key"
            }
        case .devices: switch action {
            case "device_key.registered", "device_key.revoked": "key"
            case "passkey.created", "passkey.removed": "person.badge.key"
            default: "iphone.slash"
            }
        case .alerts, .all:
            switch action {
            case "profile.updated", "consent.changed": "person"
            case "data.exported": "square.and.arrow.down"
            case "recovery_codes.created": "lifepreserver"
            case "deletion.cancelled": "arrow.uturn.backward"
            default: "exclamationmark.shield"
            }
        }
    }

    var category: Category {
        switch action {
        case "session.created", "session.logout", "login.approved", "login.rejected": .signIns
        case "session.revoked", "sessions.revoked_all", "device_key.registered", "device_key.revoked",
             "passkey.created", "passkey.removed": .devices
        default: .alerts
        }
    }

    var tone: IconTile.Tone {
        switch action {
        case "profile.updated", "consent.changed", "data.exported", "deletion.cancelled", "recovery_codes.created": .neutral
        default: category == .alerts ? .danger : .neutral
        }
    }
}

/// The user's identity verification case (`/v1/identity/verifications`).
struct IdentityVerification: Decodable, Identifiable, Hashable {
    struct Check: Decodable, Hashable {
        let name: String
        let result: String

        var title: String {
            switch name {
            case "document_authenticity": "Document is genuine"
            case "data_consistency": "Details are consistent"
            case "liveness": "Liveness check"
            case "face_match": "Face matches the document"
            default: name
            }
        }

        var isPassed: Bool { result == "passed" }
        var isFailed: Bool { result == "failed" }
    }

    let id: UUID
    let documentType: String
    let status: String
    let createdAt: Date
    let updatedAt: Date
    let decidedAt: Date?
    let checks: [Check]

    /// True only when the server says "verified" *and* every check it returned passed.
    /// Nothing on the device can make this true.
    var isVerified: Bool { status == "verified" && !checks.isEmpty && checks.allSatisfy(\.isPassed) }
    var isRejected: Bool { status == "rejected" }
    var isOpen: Bool { status == "pending" || status == "manual_review" }

    var document: DocumentKind? { DocumentKind(rawValue: documentType) }
}

enum AccountSecurityError: LocalizedError {
    /// Debug build running against the on-device stand-in instead of a server.
    case offline
    /// The server already has an open verification for this user.
    case verificationInProgress

    var errorDescription: String? {
        switch self {
        case .offline:
            "This needs the AUTHENTIC server. Set AUTHENTIC_API_URL in the Xcode scheme to use a local server."
        case .verificationInProgress:
            "You already have a verification in progress."
        }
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

    /// The newest verification case, or nil when the user never started one.
    func currentVerification() async throws -> IdentityVerification? {
        let (data, response) = try await send(makeRequest("v1/identity/verifications/current"))
        switch response.statusCode {
        case 200: return try decode(data)
        case 404: return nil
        default: throw EmailAuthError.server
        }
    }

    /// The signed-in user's gov status, or nil when the account has none (403 `gov_status_required`).
    func govStatus() async throws -> GovStatus? {
        let (data, response) = try await send(makeRequest("v1/gov/me"))
        switch response.statusCode {
        case 200: return try decode(data)
        case 403: return nil
        default: throw EmailAuthError.server
        }
    }

    /// Opens a case for review. The server starts it as pending; only document processing and
    /// reviewers can move it on.
    func startVerification(_ kind: DocumentKind) async throws -> IdentityVerification {
        var request = try makeRequest("v1/identity/verifications")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["documentType": kind.rawValue])
        let (data, response) = try await send(request)
        switch response.statusCode {
        case 201: return try decode(data)
        case 409: throw AccountSecurityError.verificationInProgress
        default: throw EmailAuthError.server
        }
    }

    // MARK: - Private

    func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try Self.decoder.decode(T.self, from: data)
        } catch {
            throw EmailAuthError.server
        }
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let (data, response) = try await send(makeRequest(path, query: query))
        guard response.statusCode == 200 else { throw EmailAuthError.server }
        return try decode(data)
    }

    func makeRequest(_ path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        guard let baseURL else { throw AccountSecurityError.offline }
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        return request
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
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
