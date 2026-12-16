import CryptoKit
import Foundation
import LocalAuthentication
import Security
import UIKit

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
        if let error = LoginApprovalError.forResponse(status: response.statusCode, problemCode: Self.problemCode(data),
                                                      problemDetail: Self.problemDetail(data)) {
            if error == .needsRebind { DeviceKeyStore.markUnbound() }
            throw error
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
        if let error = LoginApprovalError.forResponse(status: response.statusCode, problemCode: Self.problemCode(data)) {
            throw error
        }
        guard response.statusCode == 200 else { throw EmailAuthError.server }
        return try decode(data)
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
