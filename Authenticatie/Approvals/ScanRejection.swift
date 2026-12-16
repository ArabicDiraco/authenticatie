import Foundation

/// Why a scanned code was not used, for the message under the camera. The scanner only acts on an
/// AUTHENTIC sign-in link from the official sign-in host (`LoginLink`), an EU wallet code or a
/// two-step setup code. Everything else gets one of these messages and is never opened: no browser,
/// no other app.
enum ScanRejection: Equatable {
    /// Shaped like a sign-in link, but from another host or over plain http.
    case foreignSignIn(host: String)
    /// The official host, but without https (or with a port): could have been redirected.
    case insecureSignIn
    /// From the official host, but changed or damaged (the integrity hash doesn't match).
    case damagedSignIn
    /// Any other web or app link.
    case otherLink(host: String)
    /// Text that isn't a link.
    case notACode

    init(payload: String) {
        let text = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), !scheme.isEmpty else {
            self = .notACode
            return
        }
        let host = (url.host ?? "").lowercased()
        let parts = url.path.split(separator: "/").map(String.init)
        let looksLikeSignIn = parts.count == 4 && UUID(uuidString: parts[1]) != nil
        let official = host == LoginLink.webHost || (scheme == LoginLink.appScheme && host == "login")
        if official && (scheme == "https" || scheme == LoginLink.appScheme) && url.port == nil {
            self = .damagedSignIn
        } else if official {
            self = .insecureSignIn
        } else if looksLikeSignIn || host.contains("authic") || host.contains("authentic") {
            self = .foreignSignIn(host: host.isEmpty ? scheme : host)
        } else {
            self = .otherLink(host: host.isEmpty ? scheme : host)
        }
    }

    var message: String {
        switch self {
        case .foreignSignIn(let host):
            "This sign-in code comes from \(host), not from AUTHENTIC (\(LoginLink.webHost)). It was not opened. Only scan the code on the page where you are signing in."
        case .insecureSignIn:
            "This sign-in link doesn't use AUTHENTIC's secure address (https://\(LoginLink.webHost)). It was not opened."
        case .damagedSignIn:
            "This sign-in code was changed or couldn't be read correctly. Nothing was opened. Scan the code on the sign-in page again."
        case .otherLink(let host):
            "This code links to \(host). AUTHENTIC only opens AUTHENTIC sign-in, two-step setup and EU wallet codes, so nothing was opened."
        case .notACode:
            "This isn't an AUTHENTIC sign-in, two-step setup or EU wallet code."
        }
    }
}
