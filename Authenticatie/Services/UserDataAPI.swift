import Foundation

/// The user's own details (`/v1/users/me/profile`). The server encrypts names and date of birth.
/// `PUT` replaces the whole profile, so language and time zone are always sent back unchanged.
struct UserProfileDetails: Codable, Hashable {
    var firstName: String?
    var middleName: String?
    var lastName: String?
    /// "yyyy-MM-dd": a calendar date without a time zone.
    var dateOfBirth: String?
    var preferredLanguage: String?
    var timeZone: String?

    private enum CodingKeys: String, CodingKey {
        case firstName, middleName, lastName, dateOfBirth, preferredLanguage, timeZone
    }

    var birthday: Date? {
        get { dateOfBirth.flatMap(Self.dayFormatter.date(from:)) }
        set { dateOfBirth = newValue.map(Self.dayFormatter.string(from:)) }
    }

    /// GMT on both sides (here and in the date picker), so the day never shifts with the phone's time zone.
    static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

/// A request to delete the account (`/v1/users/me/deletion`).
struct AccountDeletionRequest: Decodable, Hashable {
    let status: String
    let requestedAt: Date
    let scheduledFor: Date

    var isPending: Bool { status == "pending" }
}

/// A phone that may approve logins and payments (`/v1/device-keys`).
struct ApprovalKey: Decodable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let createdAt: Date
    let lastUsedAt: Date?
    let paymentsAllowedFrom: Date
    let thisSession: Bool
}

/// A passkey of this account (`/v1/passkeys`).
struct PasskeyInfo: Decodable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let createdAt: Date
    let lastUsedAt: Date?
    let isSynced: Bool
}

/// `GET /v1/recovery/codes`. `createdAt` is nil when the user never made any.
struct RecoveryCodesStatus: Decodable, Hashable {
    let remaining: Int
    let createdAt: Date?
}

enum UserDataError: LocalizedError, Equatable {
    /// Export and deletion need a sign-in from the last few minutes.
    case signInAgain
    /// The server this app talks to doesn't have this feature yet.
    case notOnServer
    case invalidProfile(String)
    case alreadyScheduled
    case tooLateToCancel
    case lastPasskey

    var errorDescription: String? {
        switch self {
        case .signInAgain: "For your safety, sign out, sign in again and do this within 10 minutes."
        case .notOnServer: "The AUTHENTIC server doesn't support this yet. Please try again later."
        case .invalidProfile(let detail): detail
        case .alreadyScheduled: "Deleting this account is already scheduled."
        case .tooLateToCancel: "There is no scheduled deletion to cancel any more."
        case .lastPasskey: "Add another passkey before removing this one."
        }
    }

    /// The error for a response that isn't a success, from its status and problem document.
    static func forResponse(status: Int, data: Data) -> any Error {
        let code = AccountSecurityAPI.problemCode(data)
        switch (status, code) {
        case (403, "step_up_required"): return UserDataError.signInAgain
        case (409, "deletion_already_requested"): return UserDataError.alreadyScheduled
        case (409, "last_passkey"): return UserDataError.lastPasskey
        case (400, "invalid_profile"):
            struct Problem: Decodable { let errors: [String: [String]]? }
            let errors = (try? JSONDecoder().decode(Problem.self, from: data))?.errors ?? [:]
            let first = errors.sorted { $0.key < $1.key }.first?.value.first
            return UserDataError.invalidProfile(first ?? "Check your details and try again.")
        // An unknown route answers 404 without one of our problem codes.
        case (404, nil), (405, nil): return UserDataError.notOnServer
        default: return EmailAuthError.server
        }
    }
}

extension AccountSecurityAPI {
    func profile() async throws -> UserProfileDetails {
        try decode(await sendExpecting([200], makeRequest("v1/users/me/profile")))
    }

    func save(_ profile: UserProfileDetails) async throws -> UserProfileDetails {
        var request = try makeRequest("v1/users/me/profile")
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(profile)
        return try decode(await sendExpecting([200], request))
    }

    /// Everything the server holds about the user, as the JSON file it sends.
    func exportData() async throws -> Data {
        try await sendExpecting([200], makeRequest("v1/users/me/export"))
    }

    /// The scheduled deletion, or nil when there is none.
    func pendingDeletion() async throws -> AccountDeletionRequest? {
        let (data, response) = try await send(makeRequest("v1/users/me/deletion"))
        if response.statusCode == 404, Self.problemCode(data) == "no_deletion_request" { return nil }
        guard response.statusCode == 200 else { throw UserDataError.forResponse(status: response.statusCode, data: data) }
        let request: AccountDeletionRequest = try decode(data)
        return request.isPending ? request : nil
    }

    func requestDeletion() async throws -> AccountDeletionRequest {
        var request = try makeRequest("v1/users/me/deletion")
        request.httpMethod = "POST"
        return try decode(await sendExpecting([202], request))
    }

    func cancelDeletion() async throws {
        var request = try makeRequest("v1/users/me/deletion")
        request.httpMethod = "DELETE"
        let (data, response) = try await send(request)
        if response.statusCode == 404, Self.problemCode(data) == "no_deletion_request" { throw UserDataError.tooLateToCancel }
        guard response.statusCode == 204 else { throw UserDataError.forResponse(status: response.statusCode, data: data) }
    }

    /// Signs out every device except this one.
    func revokeOtherSessions() async throws {
        var request = try makeRequest("v1/sessions", query: [URLQueryItem(name: "keepCurrent", value: "true")])
        request.httpMethod = "DELETE"
        _ = try await sendExpecting([200], request)
    }

    func approvalKeys() async throws -> [ApprovalKey] {
        try decode(await sendExpecting([200], makeRequest("v1/device-keys")))
    }

    func revoke(_ key: ApprovalKey) async throws {
        var request = try makeRequest("v1/device-keys/\(key.id.uuidString)")
        request.httpMethod = "DELETE"
        let (data, response) = try await send(request)
        // Already removed is what the user wanted.
        let isGone = response.statusCode == 404 && Self.problemCode(data) == "device_key_not_found"
        guard response.statusCode == 204 || isGone else {
            throw UserDataError.forResponse(status: response.statusCode, data: data)
        }
        // This iPhone makes a brand-new key at its next approval.
        if key.thisSession { DeviceKeyStore.forget() }
    }

    func passkeys() async throws -> [PasskeyInfo] {
        try decode(await sendExpecting([200], makeRequest("v1/passkeys")))
    }

    func remove(_ passkey: PasskeyInfo) async throws {
        var request = try makeRequest("v1/passkeys/\(passkey.id.uuidString)")
        request.httpMethod = "DELETE"
        let (data, response) = try await send(request)
        // Already removed is what the user wanted.
        if response.statusCode == 404, Self.problemCode(data) == "not_found" { return }
        guard response.statusCode == 204 else { throw UserDataError.forResponse(status: response.statusCode, data: data) }
    }

    func recoveryCodes() async throws -> RecoveryCodesStatus {
        try decode(await sendExpecting([200], makeRequest("v1/recovery/codes")))
    }

    /// Makes a new set; the old one stops working. The only time the codes are readable.
    func createRecoveryCodes() async throws -> [String] {
        struct Created: Decodable { let codes: [String] }
        var request = try makeRequest("v1/recovery/codes")
        request.httpMethod = "POST"
        let created: Created = try decode(await sendExpecting([201], request))
        return created.codes
    }

    private func sendExpecting(_ statuses: Set<Int>, _ request: URLRequest) async throws -> Data {
        let (data, response) = try await send(request)
        guard statuses.contains(response.statusCode) else {
            throw UserDataError.forResponse(status: response.statusCode, data: data)
        }
        return data
    }
}
