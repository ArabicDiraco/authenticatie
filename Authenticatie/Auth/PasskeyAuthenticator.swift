import AuthenticationServices
import Foundation
import UIKit

// Passkeys (WebAuthn) for sign-in: email → code → passkey.
//
// The server (`/v1/auth/passkey`, `/v1/passkeys/register*`) creates every challenge and checks
// every answer; this file only asks iOS to create or use the passkey for `authic.org`.
// iOS only does that for an app whose entitlements list `webcredentials:authic.org` and whose
// team is listed in https://authic.org/.well-known/apple-app-site-association (see docs/PASSKEYS.md).

/// The part of the server's WebAuthn options the app needs. Field names follow WebAuthn JSON.
struct PasskeyOptionsJSON: Decodable, Hashable, Sendable {
    struct RelyingParty: Decodable, Hashable, Sendable { let id: String?; let name: String? }
    struct User: Decodable, Hashable, Sendable { let id: String; let name: String?; let displayName: String? }
    struct Descriptor: Decodable, Hashable, Sendable { let id: String }

    let challenge: String
    let rpId: String?
    let rp: RelyingParty?
    let user: User?
    let allowCredentials: [Descriptor]?
    let excludeCredentials: [Descriptor]?
}

/// Sign-in step 3: the server's challenge for an account that has a passkey.
struct PasskeySignInChallenge: Hashable, Sendable {
    let ticket: String
    let challenge: Data
    let relyingParty: String
    let allowedCredentialIDs: [Data]

    init?(ticket: String, options: PasskeyOptionsJSON) {
        guard let challenge = Data(webAuthnBase64URL: options.challenge), !challenge.isEmpty,
              let rp = options.rpId, rp == PasskeyNaming.relyingParty else { return nil }
        self.ticket = ticket
        self.challenge = challenge
        self.relyingParty = rp
        self.allowedCredentialIDs = (options.allowCredentials ?? []).compactMap { Data(webAuthnBase64URL: $0.id) }
    }
}

/// Creating a passkey: the server's options, bound to this signed-in session.
struct PasskeyRegistrationChallenge: Hashable, Sendable {
    let ceremonyId: String
    let challenge: Data
    let relyingParty: String
    let userID: Data
    let userName: String
    let excludedCredentialIDs: [Data]

    init?(ceremonyId: String, options: PasskeyOptionsJSON) {
        guard let challenge = Data(webAuthnBase64URL: options.challenge), !challenge.isEmpty,
              let rp = options.rp?.id, rp == PasskeyNaming.relyingParty,
              let user = options.user, let userID = Data(webAuthnBase64URL: user.id), !userID.isEmpty else { return nil }
        self.ceremonyId = ceremonyId
        self.challenge = challenge
        self.relyingParty = rp
        self.userID = userID
        self.userName = user.name ?? user.displayName ?? "AUTHENTIC"
        self.excludedCredentialIDs = (options.excludeCredentials ?? []).compactMap { Data(webAuthnBase64URL: $0.id) }
    }
}

/// The answer to a sign-in challenge, in WebAuthn JSON (`PublicKeyCredential` with an assertion response).
struct PasskeyAssertion: Encodable, Sendable {
    struct Response: Encodable, Sendable {
        let authenticatorData: String
        let clientDataJSON: String
        let signature: String
        let userHandle: String?
    }
    let id: String
    let rawId: String
    let type = "public-key"
    let response: Response
    let clientExtensionResults = [String: String]()
}

/// A new passkey, in WebAuthn JSON (`PublicKeyCredential` with an attestation response).
struct PasskeyRegistration: Encodable, Sendable {
    struct Response: Encodable, Sendable {
        let clientDataJSON: String
        let attestationObject: String
        let transports: [String]
    }
    let id: String
    let rawId: String
    let type = "public-key"
    let response: Response
    let clientExtensionResults = [String: String]()
}

enum PasskeyNaming {
    /// Must match the server's `Passkeys:RpId` and the app's associated domain.
    static let relyingParty = "authic.org"

    /// Shown in the passkey list ("iPhone"); never the user's own device name.
    static var deviceName: String { UIDevice.current.model }
}

enum PasskeyError: LocalizedError, Equatable {
    case cancelled
    case notAvailable
    case failed

    var errorDescription: String? {
        switch self {
        case .cancelled: "Passkey cancelled."
        case .notAvailable: "Passkeys aren't available for this app yet. This build isn't linked to authic.org."
        case .failed: "The passkey couldn't be used. Try again."
        }
    }
}

/// Asks iOS to create or use a passkey. One request at a time; iOS shows Face ID / Touch ID / passcode.
@MainActor
final class PasskeyAuthenticator: NSObject {
    private var continuation: CheckedContinuation<ASAuthorization, Error>?
    private var controller: ASAuthorizationController?

    func register(_ challenge: PasskeyRegistrationChallenge) async throws -> PasskeyRegistration {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: challenge.relyingParty)
        let request = provider.createCredentialRegistrationRequest(challenge: challenge.challenge,
                                                                   name: challenge.userName,
                                                                   userID: challenge.userID)
        request.userVerificationPreference = .required
        if #available(iOS 17.4, *) {
            request.excludedCredentials = challenge.excludedCredentialIDs.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
            }
        }
        let authorization = try await perform(request)
        guard let credential = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration,
              let attestation = credential.rawAttestationObject else { throw PasskeyError.failed }
        let id = credential.credentialID.webAuthnBase64URL()
        return PasskeyRegistration(
            id: id, rawId: id,
            response: .init(clientDataJSON: credential.rawClientDataJSON.webAuthnBase64URL(),
                            attestationObject: attestation.webAuthnBase64URL(),
                            transports: ["internal", "hybrid"]))
    }

    func signIn(_ challenge: PasskeySignInChallenge) async throws -> PasskeyAssertion {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: challenge.relyingParty)
        let request = provider.createCredentialAssertionRequest(challenge: challenge.challenge)
        request.userVerificationPreference = .required
        request.allowedCredentials = challenge.allowedCredentialIDs.map {
            ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
        }
        let authorization = try await perform(request)
        guard let credential = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion
        else { throw PasskeyError.failed }
        let id = credential.credentialID.webAuthnBase64URL()
        return PasskeyAssertion(
            id: id, rawId: id,
            response: .init(authenticatorData: credential.rawAuthenticatorData.webAuthnBase64URL(),
                            clientDataJSON: credential.rawClientDataJSON.webAuthnBase64URL(),
                            signature: credential.signature.webAuthnBase64URL(),
                            userHandle: credential.userID.map { $0.webAuthnBase64URL() }))
    }

    private func perform(_ request: ASAuthorizationRequest) async throws -> ASAuthorization {
        guard continuation == nil else { throw PasskeyError.failed }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            controller.performRequests()
        }
    }

    private func finish(_ result: Result<ASAuthorization, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }
}

extension PasskeyAuthenticator: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    nonisolated func authorizationController(controller: ASAuthorizationController,
                                             didCompleteWithAuthorization authorization: ASAuthorization) {
        MainActor.assumeIsolated { finish(.success(authorization)) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let mapped: PasskeyError
        if let error = error as? ASAuthorizationError {
            switch error.code {
            case .canceled: mapped = .cancelled
            // Missing associated domain / AASA shows up as .failed or .notHandled.
            case .notHandled, .invalidResponse: mapped = .notAvailable
            default: mapped = .failed
            }
        } else {
            mapped = .failed
        }
        MainActor.assumeIsolated { finish(.failure(mapped)) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

extension Data {
    init?(webAuthnBase64URL string: String) {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        self.init(base64Encoded: base64)
    }

    func webAuthnBase64URL() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
