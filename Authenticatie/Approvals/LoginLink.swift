import CryptoKit
import Foundation

/// A "Log in with AUTHENTIC" link, from a QR code or from another app:
///
///     https://id.authic.org/{hash}/{id}/{token}/{code}
///     authentic://login/{hash}/{id}/{token}/{code}
///
/// `id` is the request, `token` the one-time secret that proves the QR was seen, `code` the
/// six-character code shown on both screens, and `hash` an integrity check over the other three
/// (first 16 characters of base64url(SHA-256("id:token:code"))). The server decides everything
/// else; a parsed link is only a pointer to a request.
struct LoginLink: Hashable, Identifiable {
    static let webHost = "id.authic.org"
    static let appScheme = "authentic"

    let hash: String
    let id: String
    let token: String
    let code: String

    /// "K7Q-4M2"
    var displayCode: String {
        code.count == 6 ? "\(code.prefix(3))-\(code.suffix(3))" : code
    }

    init?(string: String) {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        self.init(url: url)
    }

    init?(url: URL) {
        // Exactly the link the server makes: no port, no user name, no query, no fragment.
        guard url.port == nil, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        let parts: [String]
        switch url.scheme?.lowercased() {
        case "https" where url.host?.lowercased() == Self.webHost:
            parts = url.path.split(separator: "/").map(String.init)
        case Self.appScheme where url.host?.lowercased() == "login":
            parts = url.path.split(separator: "/").map(String.init)
        default:
            return nil
        }
        guard parts.count == 4,
              UUID(uuidString: parts[1]) != nil,
              parts[2].count >= 32, parts[2].count <= 64,
              parts[2].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }),
              parts[3].count == 6, parts[3].allSatisfy({ $0.isUppercase || $0.isNumber }),
              Self.hash(id: parts[1], token: parts[2], code: parts[3]) == parts[0]
        else { return nil }
        (hash, id, token, code) = (parts[0], parts[1], parts[2], parts[3])
    }

    static func hash(id: String, token: String, code: String) -> String {
        let digest = SHA256.hash(data: Data("\(id):\(token):\(code)".utf8))
        let base64 = Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return String(base64.prefix(16))
    }
}
