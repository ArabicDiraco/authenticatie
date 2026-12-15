import CryptoKit
import Foundation
import LocalAuthentication
import Security
import UIKit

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

enum LoginApprovalError: LocalizedError {
    case notFound, expired, claimedElsewhere, alreadyAnswered, noSecureEnclave, cancelled, rejectedSignature

    var errorDescription: String? {
        switch self {
        case .notFound: "This login request doesn't exist. Scan the code again."
        case .expired: "This request has expired. Start again on the other device."
        case .claimedElsewhere: "This request was already opened on another account."
        case .alreadyAnswered: "This request was already answered."
        case .noSecureEnclave: "Approvals need an iPhone with Face ID or Touch ID and a passcode. They don't work in the Simulator."
        case .cancelled: "Face ID was cancelled. Nothing was approved."
        case .rejectedSignature: "The server didn't accept this device's signature. Try again."
        }
    }
}

/// This iPhone's approval key. The private key is created inside the Secure Enclave, can't be
/// exported, and every signature needs Face ID / Touch ID (or the passcode) of the current owner.
/// Only an encrypted handle that works on this phone's Secure Enclave is kept in the Keychain.
enum DeviceKeyStore {
    private static let service = "nl.verificatie.authenticatie.devicekey"

    private struct Stored: Codable {
        let keyHandle: Data
        let serverId: UUID
    }

    static var isAvailable: Bool { SecureEnclave.isAvailable }

    /// The registered key, creating and registering one first if needed.
    @MainActor
    static func registeredKey(api: AccountSecurityAPI) async throws -> (id: UUID, handle: Data) {
        if let stored = load() { return (stored.serverId, stored.keyHandle) }
        guard isAvailable else { throw LoginApprovalError.noSecureEnclave }

        // Creating the key and signing the proof both show Face ID: off the main thread.
        let (handle, publicKey, proof) = try await Task.detached(priority: .userInitiated) {
            var error: Unmanaged<CFError>?
            // .biometryCurrentSet: adding a new face or fingerprint invalidates the key, as in banking apps.
            guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                                               [.privateKeyUsage, .biometryCurrentSet], &error) else {
                throw LoginApprovalError.noSecureEnclave
            }
            let context = LAContext()
            context.localizedReason = "Set up approvals on this iPhone"
            let key: SecureEnclave.P256.Signing.PrivateKey
            do {
                key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access, authenticationContext: context)
            } catch {
                throw LoginApprovalError.noSecureEnclave
            }
            let publicKey = key.publicKey.x963Representation
            let proof = try sign(ApprovalPayload.registration(publicKey: publicKey), handle: key.dataRepresentation,
                                 reason: "Set up approvals on this iPhone")
            return (key.dataRepresentation, publicKey, proof)
        }.value
        let serverId = try await api.registerDeviceKey(publicKey: publicKey, name: UIDevice.current.model, signature: proof)
        save(Stored(keyHandle: handle, serverId: serverId))
        return (serverId, handle)
    }

    /// Signs with Face ID, off the main thread. Throws `.cancelled` if the user cancels.
    static func signAsync(_ payload: String, handle: Data, reason: String) async throws -> Data {
        try await Task.detached(priority: .userInitiated) { try sign(payload, handle: handle, reason: reason) }.value
    }

    /// Blocks until Face ID answers: never call on the main thread.
    nonisolated static func sign(_ payload: String, handle: Data, reason: String) throws -> Data {
        let context = LAContext()
        context.localizedReason = reason
        do {
            let key = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: handle, authenticationContext: context)
            return try key.signature(for: Data(payload.utf8)).derRepresentation
        } catch let error as LAError where error.code == .userCancel || error.code == .appCancel || error.code == .systemCancel {
            throw LoginApprovalError.cancelled
        } catch {
            if (error as NSError).code == Int(errSecUserCanceled) { throw LoginApprovalError.cancelled }
            // The key no longer opens (e.g. Face ID was re-enrolled): forget it, a new one is set up next time.
            forget()
            throw LoginApprovalError.rejectedSignature
        }
    }

    /// After the server says the key is unknown (revoked elsewhere), start over.
    nonisolated static func forget() { SecItemDelete(query() as CFDictionary) }

    nonisolated private static func query() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "approval-key"]
    }

    private static func load() -> Stored? {
        var q = query()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Stored.self, from: data)
    }

    private static func save(_ stored: Stored) {
        guard let data = try? JSONEncoder().encode(stored) else { return }
        SecItemDelete(query() as CFDictionary)
        var q = query()
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

extension AccountSecurityAPI {
    func claim(_ link: LoginLink) async throws -> LoginRequestDetails {
        var request = try makeRequest("v1/login-requests/\(link.id)/claim")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["token": link.token])
        let (data, response) = try await send(request)
        return try decision(data, response)
    }

    func decide(_ details: LoginRequestDetails, _ decision: ApprovalDecision, deviceKeyId: UUID?, signature: Data?) async throws -> LoginRequestDetails {
        var request = try makeRequest("v1/login-requests/\(details.id)/\(decision.rawValue)")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: String] = [:]
        if let deviceKeyId { body["deviceKeyId"] = deviceKeyId.uuidString.lowercased() }
        if let signature { body["signature"] = signature.base64EncodedString() }
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await send(request)
        if response.statusCode == 400 {
            if Self.problemCode(data) == "unknown_device_key" { DeviceKeyStore.forget() }
            throw LoginApprovalError.rejectedSignature
        }
        return try self.decision(data, response)
    }

    func registerDeviceKey(publicKey: Data, name: String, signature: Data) async throws -> UUID {
        struct Created: Decodable { let id: UUID }
        var request = try makeRequest("v1/device-keys")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "publicKey": publicKey.base64EncodedString(), "name": name, "signature": signature.base64EncodedString(),
        ])
        let (data, response) = try await send(request)
        guard response.statusCode == 201 else { throw EmailAuthError.server }
        let created: Created = try decode(data)
        return created.id
    }

    nonisolated static func problemCode(_ data: Data) -> String? {
        struct Problem: Decodable { let code: String? }
        return (try? JSONDecoder().decode(Problem.self, from: data))?.code
    }

    private func decision(_ data: Data, _ response: HTTPURLResponse) throws -> LoginRequestDetails {
        switch response.statusCode {
        case 200: return try decode(data)
        case 404: throw LoginApprovalError.notFound
        case 410: throw LoginApprovalError.expired
        case 409:
            throw Self.problemCode(data) == "login_request_claimed" ? LoginApprovalError.claimedElsewhere : LoginApprovalError.alreadyAnswered
        default: throw EmailAuthError.server
        }
    }
}

/// Holds a link that arrived (QR scan, another app, a URL) until the user can act on it.
@Observable
@MainActor
final class ApprovalRouter {
    var pending: LoginLink?

    func handle(_ url: URL) -> Bool {
        guard let link = LoginLink(url: url) else { return false }
        pending = link
        return true
    }
}
