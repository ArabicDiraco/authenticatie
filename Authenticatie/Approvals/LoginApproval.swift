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
    /// The server's new-device payment delay; the text says from when payments are possible.
    case deviceTooNew(String)
    case keyBelongsToOtherAccount, tooManyDevices
    /// The key isn't bound to this sign-in session (yet); bind it and try again.
    case needsRebind
    /// Jailbreak or code injection detected: payments are refused on this iPhone.
    case compromisedDevice

    var errorDescription: String? {
        switch self {
        case .notFound: "This login request doesn't exist. Scan the code again."
        case .expired: "This request has expired. Start again on the other device."
        case .claimedElsewhere: "This request was already opened on another account."
        case .alreadyAnswered: "This request was already answered."
        case .noSecureEnclave: "Approvals need an iPhone with Face ID or Touch ID and a passcode. They don't work in the Simulator."
        case .cancelled: "Face ID was cancelled. Nothing was approved."
        case .rejectedSignature: "The server didn't accept this device's signature. Try again."
        case .deviceTooNew(let detail): detail
        case .keyBelongsToOtherAccount: "This iPhone's approval key belongs to another account. A new one is set up next time."
        case .tooManyDevices: "You have too many devices for approvals. Remove an old one in Trusted Devices."
        case .needsRebind: "This iPhone needs to confirm its approval key again. Try again."
        case .compromisedDevice: "This iPhone appears to be modified (jailbroken). For your safety, payments can't be approved on it."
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
        let publicKey: Data
        let serverId: UUID
        /// False after a sign-in or sign-out: the server binds keys to one session, so the key must
        /// be registered again (same key, same trust) before it can approve.
        var bound: Bool
    }

    static var isAvailable: Bool { SecureEnclave.isAvailable }

    /// The registered key, creating and registering one first if needed.
    @MainActor
    static func registeredKey(api: AccountSecurityAPI) async throws -> (id: UUID, handle: Data) {
        if let stored = load() {
            if stored.bound { return (stored.serverId, stored.keyHandle) }
            // New session on this iPhone: bind the SAME Secure Enclave key again. The server keeps
            // its trust (payments) after a normal logout, because only this phone holds that key.
            do {
                let proof = try await signAsync(ApprovalPayload.registration(publicKey: stored.publicKey),
                                                handle: stored.keyHandle, reason: "Confirm this iPhone for approvals")
                let serverId = try await api.registerDeviceKey(publicKey: stored.publicKey, name: UIDevice.current.model, signature: proof)
                save(Stored(keyHandle: stored.keyHandle, publicKey: stored.publicKey, serverId: serverId, bound: true))
                return (serverId, stored.keyHandle)
            } catch LoginApprovalError.keyBelongsToOtherAccount {
                forget() // another account signed in on this phone: it gets its own key
            } catch LoginApprovalError.rejectedSignature {
                forget() // the key no longer opens (Face ID changed): start over
            }
        }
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
        save(Stored(keyHandle: handle, publicKey: publicKey, serverId: serverId, bound: true))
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

    /// Deletes the key handle: the next approval creates a brand-new key (a "new device" for payments).
    nonisolated static func forget() { SecItemDelete(query() as CFDictionary) }

    /// After sign-in, sign-out, or when the server no longer accepts the key in this session.
    nonisolated static func markUnbound() {
        guard var stored = load(), stored.bound else { return }
        stored.bound = false
        save(stored)
    }

    nonisolated private static func query() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "approval-key"]
    }

    nonisolated private static func load() -> Stored? {
        var q = query()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Stored.self, from: data)
    }

    nonisolated private static func save(_ stored: Stored) {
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
            if Self.problemCode(data) == "unknown_device_key" {
                DeviceKeyStore.markUnbound()
                throw LoginApprovalError.needsRebind
            }
            throw LoginApprovalError.rejectedSignature
        }
        if response.statusCode == 403, Self.problemCode(data) == "device_too_new" {
            throw LoginApprovalError.deviceTooNew(Self.problemDetail(data)
                ?? "Payments can't be approved from a newly added iPhone for 24 hours. Logins work right away.")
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
        // 201: new key. 200: this phone's existing key bound to the new session.
        switch (response.statusCode, Self.problemCode(data)) {
        case (200, _), (201, _): break
        case (409, "device_key_exists"): throw LoginApprovalError.keyBelongsToOtherAccount
        case (409, "too_many_device_keys"): throw LoginApprovalError.tooManyDevices
        default: throw EmailAuthError.server
        }
        let created: Created = try decode(data)
        return created.id
    }

    nonisolated static func problemDetail(_ data: Data) -> String? {
        struct Problem: Decodable { let detail: String? }
        return (try? JSONDecoder().decode(Problem.self, from: data))?.detail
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

/// Holds a link that arrived (QR scan, another app, a URL) until the user can act on it:
/// a "Log in with AUTHENTIC" request, or an EU wallet offer or presentation request.
@Observable
@MainActor
final class ApprovalRouter {
    var pending: LoginLink?
    var pendingWallet: WalletLink?

    func handle(_ url: URL) -> Bool {
        if let link = LoginLink(url: url) {
            pending = link
            return true
        }
        if let link = WalletLink(url: url) {
            pendingWallet = link
            return true
        }
        return false
    }
}
