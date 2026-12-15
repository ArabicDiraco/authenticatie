import Foundation
import EudiWalletKit
import OpenID4VCI
import JOSESwift

/// Gets wallet attestations from a wallet provider, as OpenID4VCI issuers require (HAIP):
/// - a wallet instance attestation, bound to a key that proves "this is a genuine wallet app";
/// - key attestations for the document keys the issuer binds a credential to.
///
/// The keys are made by EUDI Wallet Kit in the Secure Enclave; only public keys are sent.
/// Default: the EU reference wallet provider for development and testing. A production wallet
/// needs its own certified wallet provider (see docs/EU_WALLET.md).
struct WalletProviderClient: WalletAttestationsProvider {
    let baseURL: URL
    var session: URLSession = .shared

    func getWalletAttestation(signingKey: SigningKeyProxy) async throws -> String {
        let jwk = try signingKey.getPublicJWK().toDictionary()
        let body = try JSONSerialization.data(withJSONObject: ["jwk": jwk])
        let response: InstanceAttestation = try await post("wallet-instance-attestation/jwk", body: body)
        return response.walletInstanceAttestation
    }

    func getKeysAttestation(keys: [any JWK], nonce: String?) async throws -> String {
        var payload: [String: Any] = ["jwkSet": ["keys": try keys.map { try $0.toDictionary() }]]
        if let nonce { payload["nonce"] = nonce }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let response: KeyAttestation = try await post("key-attestation/jwk-set", body: body)
        return response.keyAttestation
    }

    private struct InstanceAttestation: Decodable { let walletInstanceAttestation: String }
    private struct KeyAttestation: Decodable { let keyAttestation: String }

    private func post<T: Decodable>(_ path: String, body: Data) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body
        request.timeoutInterval = 30
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw EUWalletError.walletProviderRefused
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
