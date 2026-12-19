import SwiftUI
import UIKit

/// Company logos from logo.dev (https://logo.dev), loaded with the app's *publishable* key
/// (Info.plist `LogoDevPublishableKey`). Each logo is downloaded once and kept on this device;
/// unknown services show the monogram tile. Privacy: logo.dev sees which service domains are
/// requested (never codes, secrets or account names). The user can turn logos off in Security Settings.
enum ServiceLogos {
    static let enabledKey = "showServiceLogos"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static var publishableKey: String? {
        let key = Bundle.main.object(forInfoDictionaryKey: "LogoDevPublishableKey") as? String
        return key?.hasPrefix("pk_") == true ? key : nil
    }

    /// Issuer name → website, for the common two-step services (`Resources/ServiceDomains.json`).
    /// Every entry was checked against logo.dev; extend the JSON file to add more.
    static let known: [String: String] = {
        guard let url = Bundle.main.url(forResource: "ServiceDomains", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return table
    }()

    /// Logos logo.dev doesn't have (our own brands), shipped in the asset catalog.
    static let bundledLogos: [String: String] = [
        "authic.org": "BrandAuthentic",
        "diraco.com": "BrandDiraco", // add the official Diraco logo as this image set to show it
    ]

    /// Mail providers: an address there says nothing about which service the account is for.
    private static let mailProviders: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "icloud.com", "me.com", "yahoo.com",
        "proton.me", "protonmail.com", "aol.com", "gmx.com", "gmx.net", "ziggo.nl", "kpnmail.nl", "hotmail.nl", "live.nl",
    ]

    /// Words that issuers add to their name ("GitHub, Inc.", "Microsoft account", "Okta SSO").
    private static let noise: Set<String> = [
        "inc", "inc.", "llc", "ltd", "ltd.", "gmbh", "bv", "b.v.", "nv", "n.v.", "corp", "corp.", "corporation", "co", "co.",
        "account", "accounts", "login", "log-in", "sign-in", "signin", "sso", "2fa", "mfa", "otp", "auth", "authenticator",
        "verification", "security", "enterprise", "business", "online", "app", "the",
    ]

    /// Best guess of the service's web domain, from the issuer (or account name) in its QR code.
    static func domain(for name: String) -> String? {
        var raw = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !raw.isEmpty else { return nil }

        // "me@company.com" as the only label: the company's domain, unless it is a mail provider.
        if raw.contains("@") {
            guard let host = raw.split(separator: "@").last.map(String.init), host.contains("."),
                  !mailProviders.contains(host) else { return nil }
            return known[host] ?? host
        }
        // "https://www.github.com/login" → "github.com"
        if let url = URL(string: raw), let host = url.host, url.scheme != nil { raw = host }
        if raw.hasPrefix("www.") { raw.removeFirst(4) }
        if let hit = known[raw] { return hit }
        if raw.contains("."), !raw.contains(" "), raw.allSatisfy({ $0.isLetter || $0.isNumber || ".-".contains($0) }) {
            return raw
        }

        // "GitHub, Inc. (Enterprise)" → "github"
        raw = raw.replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
        for separator in [" - ", " | ", " – ", ":", ","] {
            if let first = raw.components(separatedBy: separator).first { raw = first }
        }
        let words = raw.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init).filter { !noise.contains($0) }
        guard !words.isEmpty else { return nil }
        let joined = words.joined(separator: " ")
        if let hit = known[joined] { return hit }
        if let hit = known[words[0]] { return hit }
        let compact = words.joined().filter { $0.isLetter || $0.isNumber }
        if let hit = known[compact] { return hit }
        guard compact.count >= 2 else { return nil }
        return "\(compact).com"
    }

    static func url(for domain: String, size: Int) -> URL? {
        guard let key = publishableKey,
              let host = domain.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else { return nil }
        return URL(string: "https://img.logo.dev/\(host)?token=\(key)&size=\(size)&format=png&retina=true&fallback=404")
    }
}

/// Memory + disk cache. Only a real "no logo" answer (404) is remembered as a miss; a network
/// error is retried the next time the icon appears.
actor LogoCache {
    static let shared = LogoCache()

    private let memory = NSCache<NSString, UIImage>()
    private var misses: Set<String> = []
    private enum Fetch { case logo(UIImage), missing, failed }
    private var inFlight: [String: Task<Fetch, Never>] = [:]
    private let directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appending(path: "ServiceLogos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func image(for domain: String) async -> UIImage? {
        if let hit = memory.object(forKey: domain as NSString) { return hit }
        if misses.contains(domain) { return nil }
        let file = directory.appending(path: domain.replacingOccurrences(of: "/", with: "_") + ".png")
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            memory.setObject(image, forKey: domain as NSString)
            return image
        }
        if let running = inFlight[domain] {
            if case .logo(let image) = await running.value { return image }
            return nil
        }

        if let asset = ServiceLogos.bundledLogos[domain] {
            return UIImage(named: asset) // our own brands; nil (monogram) if the asset isn't added
        }

        let task = Task<Fetch, Never> {
            guard let url = ServiceLogos.url(for: domain, size: 128) else { return .failed }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let status = (response as? HTTPURLResponse)?.statusCode else { return .failed }
            if status == 404 { return .missing }
            guard status == 200, let image = UIImage(data: data) else { return .failed }
            try? data.write(to: file, options: [.atomic, .completeFileProtection])
            return .logo(image)
        }
        inFlight[domain] = task
        let result = await task.value
        inFlight[domain] = nil
        switch result {
        case .logo(let image):
            memory.setObject(image, forKey: domain as NSString)
            return image
        case .missing:
            misses.insert(domain)
            return nil
        case .failed:
            return nil
        }
    }
}
