import Foundation

enum OTPAlgorithm: String, Codable, CaseIterable, Identifiable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"

    var id: String { rawValue }
}

/// A TOTP (RFC 6238) account, as used for two-factor authentication.
struct Account: Identifiable, Codable, Hashable {
    var id = UUID()
    var issuer: String
    var name: String
    var secret: Data
    var algorithm: OTPAlgorithm = .sha1
    var digits: Int = 6
    var period: Int = 30

    var displayTitle: String {
        issuer.isEmpty ? name : issuer
    }

    func code(at date: Date = .now) -> String {
        TOTP.code(secret: secret, date: date, period: period, digits: digits, algorithm: algorithm)
    }

    func secondsRemaining(at date: Date = .now) -> Int {
        let elapsed = Int(date.timeIntervalSince1970) % period
        return period - elapsed
    }
}

// MARK: - otpauth:// URI

extension Account {
    /// Parses a URI of the form
    /// `otpauth://totp/Issuer:account?secret=BASE32&issuer=Issuer&algorithm=SHA1&digits=6&period=30`.
    init?(otpauth string: String) {
        guard let components = URLComponents(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "otpauth",
              components.host?.lowercased() == "totp"
        else { return nil }

        var label = components.path
        if label.hasPrefix("/") { label.removeFirst() }

        var issuer = ""
        var name = label
        if let colon = label.firstIndex(of: ":") {
            issuer = String(label[..<colon]).trimmingCharacters(in: .whitespaces)
            name = String(label[label.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        }

        let items = components.queryItems ?? []
        func query(_ key: String) -> String? {
            items.first { $0.name.lowercased() == key }?.value
        }

        guard let secretString = query("secret"),
              let secret = Base32.decode(secretString),
              !secret.isEmpty
        else { return nil }

        if let queryIssuer = query("issuer"), !queryIssuer.isEmpty {
            issuer = queryIssuer
        }

        self.issuer = issuer
        self.name = name
        self.secret = secret
        self.algorithm = OTPAlgorithm(rawValue: (query("algorithm") ?? "SHA1").uppercased()) ?? .sha1

        let digits = Int(query("digits") ?? "") ?? 6
        self.digits = (6...8).contains(digits) ? digits : 6

        let period = Int(query("period") ?? "") ?? 30
        self.period = period > 0 ? period : 30
    }
}
