import CryptoKit
import Foundation

/// Time-based one-time passwords (RFC 6238), built on HOTP (RFC 4226).
enum TOTP {
    static func code(
        secret: Data,
        date: Date = .now,
        period: Int = 30,
        digits: Int = 6,
        algorithm: OTPAlgorithm = .sha1
    ) -> String {
        let counter = UInt64(max(0, date.timeIntervalSince1970) / Double(period))
        return hotp(secret: secret, counter: counter, digits: digits, algorithm: algorithm)
    }

    static func hotp(secret: Data, counter: UInt64, digits: Int, algorithm: OTPAlgorithm) -> String {
        var bigEndian = counter.bigEndian
        let message = withUnsafeBytes(of: &bigEndian) { Data($0) }
        let key = SymmetricKey(data: secret)

        let mac: [UInt8]
        switch algorithm {
        case .sha1:
            mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256:
            mac = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512:
            mac = Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }

        // Dynamic truncation (RFC 4226 §5.3)
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let truncated = (UInt32(mac[offset] & 0x7f) << 24)
            | (UInt32(mac[offset + 1]) << 16)
            | (UInt32(mac[offset + 2]) << 8)
            | UInt32(mac[offset + 3])

        var modulo: UInt32 = 1
        for _ in 0..<digits { modulo *= 10 }

        let value = String(truncated % modulo)
        return String(repeating: "0", count: max(0, digits - value.count)) + value
    }
}
