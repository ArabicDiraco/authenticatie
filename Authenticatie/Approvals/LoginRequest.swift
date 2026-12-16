import Foundation

// The parts of "Log in with AUTHENTIC" that need no iPhone: the request as the server describes
// it, the text the Secure Enclave signs, and which answers may be shown as what. Foundation only,
// so the unit tests also run on Linux. The Face ID and Secure Enclave side is in LoginApproval.swift.

/// A login or payment request as the server describes it after the link was claimed.
struct LoginRequestDetails: Decodable, Identifiable, Hashable {
    struct Transaction: Decodable, Hashable {
        /// Exactly as the server formats it ("125.50"); signed verbatim.
        let amount: String
        let currency: String
        let recipient: String

        var formattedAmount: String {
            guard let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) else { return "\(amount) \(currency)" }
            return value.formatted(.currency(code: currency))
        }
    }

    let id: String
    let clientId: String
    let clientName: String
    let clientDomain: String?
    let channel: String
    let code: String
    let displayCode: String
    let challenge: String
    let createdAt: Date
    let expiresAt: Date
    let requesterIp: String?
    let requesterUserAgent: String?
    let requesterLocation: String?
    let transaction: Transaction?
    let returnUrl: String?
    let status: String

    var isPayment: Bool { transaction != nil }

    /// "Chrome on macOS", from the browser's user agent the service passed on.
    var requesterDevice: String? { RequesterDevice.describe(requesterUserAgent) }
}

enum ApprovalDecision: String {
    case approve, reject
}

/// The exact text the Secure Enclave signs. Must match the server's `ApprovalRules.Payload` byte for byte.
enum ApprovalPayload {
    static func make(_ d: LoginRequestDetails, decision: ApprovalDecision) -> String {
        let transaction = d.transaction.map { "\($0.amount) \($0.currency) to \($0.recipient)" } ?? "none"
        return [
            "AUTHENTIC-APPROVAL-v1",
            "id=\(d.id)",
            "client=\(d.clientId)",
            "code=\(d.code)",
            "challenge=\(d.challenge)",
            "transaction=\(transaction)",
            "decision=\(decision.rawValue)",
        ].joined(separator: "\n")
    }

    static func registration(publicKey: Data) -> String {
        "AUTHENTIC-DEVICE-KEY-v1\n" + publicKey.base64EncodedString()
    }
}

enum LoginApprovalError: LocalizedError, Equatable {
    case notFound, expired, claimedElsewhere, alreadyAnswered, noSecureEnclave, cancelled, rejectedSignature
    /// The server's new-device payment delay; the text says from when payments are possible.
    case deviceTooNew(String)
    /// The service paused payment approvals after a security alert on this account (logins still work).
    case accountFlagged(String)
    case keyBelongsToOtherAccount, tooManyDevices
    /// The key isn't bound to this sign-in session (yet); bind it and try again.
    case needsRebind
    /// Jailbreak or code injection detected: payments are refused on this iPhone.
    case compromisedDevice
    /// The server answered, but not with the outcome that was asked for. Nothing is shown as done.
    case unexpectedAnswer

    var errorDescription: String? {
        switch self {
        case .notFound: "This login request doesn't exist. Scan the code again."
        case .expired: "This request has expired. Start again on the other device."
        case .claimedElsewhere: "This request was already opened on another account."
        case .alreadyAnswered: "This request was already answered. Start again on the other device if you still want to log in."
        case .noSecureEnclave: "Approvals need an iPhone with Face ID or Touch ID and a passcode. They don't work in the Simulator."
        case .cancelled: "Face ID was cancelled. Nothing was approved."
        case .rejectedSignature: "The server didn't accept this device's signature. Try again."
        case .deviceTooNew(let detail): detail
        case .accountFlagged(let detail): detail
        case .keyBelongsToOtherAccount: "This iPhone's approval key belongs to another account. A new one is set up next time."
        case .tooManyDevices: "You have too many devices for approvals. Remove an old one in Trusted Devices."
        case .needsRebind: "This iPhone needs to confirm its approval key again. Try again."
        case .compromisedDevice: "This iPhone appears to be modified (jailbroken). For your safety, payments can't be approved on it."
        case .unexpectedAnswer: "AUTHENTIC couldn't confirm the answer. Nothing was approved. Start again on the other device."
        }
    }

    /// The error for a claim, approve or reject answer that isn't a success. `nil` for a 2xx answer,
    /// and for answers this flow doesn't know (the caller reports a general server error).
    static func forResponse(status: Int, problemCode: String?, problemDetail: String? = nil) -> LoginApprovalError? {
        switch (status, problemCode) {
        case (200..<300, _): nil
        case (404, _): .notFound
        case (410, _): .expired
        case (409, "login_request_claimed"): .claimedElsewhere
        case (409, _): .alreadyAnswered
        case (400, "unknown_device_key"): .needsRebind
        case (400, _): .rejectedSignature
        case (403, "device_too_new"):
            .deviceTooNew(problemDetail ?? "Payments can't be approved from a newly added iPhone for 24 hours. Logins work right away.")
        case (403, "account_flagged"):
            .accountFlagged(problemDetail ?? "This service has paused payment approvals while its fraud team reviews a security alert on your account. They will contact you.")
        default: nil
        }
    }
}

/// Which server answers the approval screen may act on. Only an open request can be answered, and
/// "approved" is only shown when the server itself says so for the decision just made.
enum ApprovalState {
    /// After claiming a scanned link: a request that is already approved, rejected or expired is an
    /// error, never a result. (The server answers a repeat scan by the same account with the old
    /// outcome; showing that as "You're logged in" would look like a new approval.)
    static func checkOpen(_ details: LoginRequestDetails) throws {
        switch details.status {
        case "pending", "claimed": return
        case "expired": throw LoginApprovalError.expired
        case "approved", "rejected": throw LoginApprovalError.alreadyAnswered
        default: throw LoginApprovalError.unexpectedAnswer
        }
    }

    /// After approve or reject: the server must report exactly that outcome.
    static func checkDecided(_ details: LoginRequestDetails, as decision: ApprovalDecision) throws {
        let expected = decision == .approve ? "approved" : "rejected"
        guard details.status == expected else { throw LoginApprovalError.unexpectedAnswer }
    }
}

/// A short description of the browser and computer a request came from, for the approval screen.
enum RequesterDevice {
    static func describe(_ userAgent: String?) -> String? {
        guard let agent = userAgent?.trimmingCharacters(in: .whitespacesAndNewlines), !agent.isEmpty else { return nil }
        let browser = browserName(agent)
        let system = systemName(agent)
        switch (browser, system) {
        case let (b?, s?): return "\(b) on \(s)"
        case let (b?, nil): return b
        case let (nil, s?): return s
        default: return String(agent.prefix(60))
        }
    }

    private static func browserName(_ a: String) -> String? {
        // Order matters: Edge and Opera also say "Chrome", Chrome also says "Safari".
        if a.contains("Edg/") || a.contains("EdgA/") || a.contains("EdgiOS/") { return "Edge" }
        if a.contains("OPR/") || a.contains("OPiOS/") { return "Opera" }
        if a.contains("SamsungBrowser/") { return "Samsung Internet" }
        if a.contains("Firefox/") || a.contains("FxiOS/") { return "Firefox" }
        if a.contains("Chrome/") || a.contains("CriOS/") { return "Chrome" }
        if a.contains("Safari/") && a.contains("Version/") { return "Safari" }
        return nil
    }

    private static func systemName(_ a: String) -> String? {
        if a.contains("iPad") { return "iPad" }
        if a.contains("iPhone") { return "iPhone" }
        if a.contains("Android") { return "Android" }
        if a.contains("CrOS") { return "ChromeOS" }
        if a.contains("Mac OS X") || a.contains("Macintosh") { return "macOS" }
        if a.contains("Windows") { return "Windows" }
        if a.contains("Linux") { return "Linux" }
        return nil
    }
}
