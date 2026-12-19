import CryptoKit
import Foundation
import Security

/// TLS certificate pinning for the AUTHENTIC API.
///
/// Every request still goes through Apple's normal TLS checks (App Transport Security: TLS 1.2+,
/// valid certificate chain, host name). On top of that, for hosts listed in `AUTHENTICPinnedKeys`
/// (Info.plist), at least one certificate in the server's chain must have a pinned public key
/// (SHA-256 of the SubjectPublicKeyInfo, base64), or the connection is refused.
///
/// Pinning keys rather than certificates means normal renewals keep working. Always pin a backup
/// key too (CERTIFICATES.md), or a key change locks every installed app out.
///
/// Info.plist:
/// ```
/// AUTHENTICPinnedKeys = { "api.authic.org" = ["<current key pin>", "<backup key pin>"] }
/// ```
enum PinnedSession {
    /// Use for every request to the AUTHENTIC API.
    static let shared: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral   // no disk cache, no cookies kept
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration, delegate: PinningDelegate(pins: PinConfig.load()), delegateQueue: nil)
    }()
}

/// Pins per host, from Info.plist.
struct PinConfig: Sendable {
    let pins: [String: Set<String>]

    static func load(bundle: Bundle = .main) -> PinConfig {
        let raw = bundle.object(forInfoDictionaryKey: "AUTHENTICPinnedKeys") as? [String: [String]] ?? [:]
        return PinConfig(pins: raw.reduce(into: [:]) { result, entry in
            let values = Set(entry.value.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
            if !values.isEmpty { result[entry.key.lowercased()] = values }
        })
    }

    func pins(for host: String) -> Set<String>? { pins[host.lowercased()] }
}

final class PinningDelegate: NSObject, URLSessionDelegate, Sendable {
    private let config: PinConfig

    init(pins: PinConfig) { self.config = pins }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge)
        async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust else {
            return (.performDefaultHandling, nil)
        }
        // No pins for this host: Apple's standard evaluation only (still full TLS).
        guard let pins = config.pins(for: challenge.protectionSpace.host) else {
            return (.performDefaultHandling, nil)
        }
        // First the normal chain and host-name check, then the pin.
        guard SecTrustEvaluateWithError(trust, nil),
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              chain.contains(where: { SPKI.pin(of: $0).map(pins.contains) ?? false }) else {
            return (.cancelAuthenticationChallenge, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }
}

/// SubjectPublicKeyInfo hashing, as `openssl pkey -pubout -outform der | openssl dgst -sha256`.
enum SPKI {
    /// DER prefixes that turn a raw key (as returned by `SecKeyCopyExternalRepresentation`) into SPKI.
    static let headers: [String: [UInt8]] = [
        "ec256": [0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01,
                  0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00],
        "ec384": [0x30, 0x76, 0x30, 0x10, 0x06, 0x07, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01,
                  0x06, 0x05, 0x2B, 0x81, 0x04, 0x00, 0x22, 0x03, 0x62, 0x00],
        "rsa2048": [0x30, 0x82, 0x01, 0x22, 0x30, 0x0D, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D,
                    0x01, 0x01, 0x01, 0x05, 0x00, 0x03, 0x82, 0x01, 0x0F, 0x00],
        "rsa4096": [0x30, 0x82, 0x02, 0x22, 0x30, 0x0D, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D,
                    0x01, 0x01, 0x01, 0x05, 0x00, 0x03, 0x82, 0x02, 0x0F, 0x00],
    ]

    /// base64(SHA-256(SPKI)) for a raw key of a known type, else nil (unknown key types never match).
    static func pin(rawKey: Data, type: String, bits: Int) -> String? {
        let ec = kSecAttrKeyTypeECSECPrimeRandom as String
        let rsa = kSecAttrKeyTypeRSA as String
        let name: String
        switch bits {
        case 256 where type == ec: name = "ec256"
        case 384 where type == ec: name = "ec384"
        case 2048 where type == rsa: name = "rsa2048"
        case 4096 where type == rsa: name = "rsa4096"
        default: return nil
        }
        guard let header = headers[name] else { return nil }
        return Data(SHA256.hash(data: Data(header) + rawKey)).base64EncodedString()
    }

    static func pin(of certificate: SecCertificate) -> String? {
        guard let key = SecCertificateCopyKey(certificate),
              let raw = SecKeyCopyExternalRepresentation(key, nil) as Data?,
              let attributes = SecKeyCopyAttributes(key) as? [String: Any],
              let type = attributes[kSecAttrKeyType as String] as? String,
              let bits = attributes[kSecAttrKeySizeInBits as String] as? Int else { return nil }
        return pin(rawKey: raw, type: type, bits: bits)
    }
}
