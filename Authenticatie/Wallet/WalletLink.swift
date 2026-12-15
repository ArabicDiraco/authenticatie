import Foundation

/// A link for the EU Digital Identity Wallet, from a QR code or another app:
/// - a credential offer (OpenID4VCI): an issuer offers to put a document in the wallet;
/// - a presentation request (OpenID4VP): a verifier asks to see data from a document.
///
/// Only recognises the link; nothing is fetched here. Kept free of the EUDI Wallet Kit so it can be
/// unit tested on its own.
enum WalletLink: Identifiable, Equatable, Hashable {
    case credentialOffer(String)
    case presentation(String)

    static let offerSchemes: Set<String> = ["openid-credential-offer", "haip-vci"]
    static let presentationSchemes: Set<String> = ["openid4vp", "eudi-openid4vp", "mdoc-openid4vp", "haip-vp", "haip"]

    var id: String { raw }

    var raw: String {
        switch self {
        case .credentialOffer(let value), .presentation(let value): value
        }
    }

    init?(url: URL) {
        self.init(string: url.absoluteString)
    }

    init?(string: String) {
        let value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count <= 8192, let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased() else { return nil }
        let query = Set((components.queryItems ?? []).map(\.name))

        if Self.offerSchemes.contains(scheme) {
            guard query.contains("credential_offer") || query.contains("credential_offer_uri") else { return nil }
            self = .credentialOffer(value)
        } else if Self.presentationSchemes.contains(scheme) {
            guard query.contains("request_uri") || query.contains("request") || query.contains("client_id") else { return nil }
            self = .presentation(value)
        } else if scheme == "https", components.host != nil {
            // Issuers and verifiers may also use an https link with the same parameters.
            if query.contains("credential_offer") || query.contains("credential_offer_uri") {
                self = .credentialOffer(value)
            } else if query.contains("client_id") && (query.contains("request_uri") || query.contains("request")) {
                self = .presentation(value)
            } else {
                return nil
            }
        } else {
            return nil
        }
    }
}
