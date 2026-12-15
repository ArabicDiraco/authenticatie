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

    private static let known: [String: String] = [
        "github": "github.com", "gitlab": "gitlab.com", "bitbucket": "bitbucket.org", "google": "google.com",
        "google workspace": "google.com", "gmail": "google.com", "microsoft": "microsoft.com", "outlook": "microsoft.com",
        "azure": "azure.microsoft.com", "apple": "apple.com", "icloud": "apple.com", "amazon": "amazon.com",
        "aws": "aws.amazon.com", "amazon web services": "aws.amazon.com", "slack": "slack.com", "figma": "figma.com",
        "dropbox": "dropbox.com", "facebook": "facebook.com", "meta": "meta.com", "instagram": "instagram.com",
        "twitter": "x.com", "x": "x.com", "linkedin": "linkedin.com", "discord": "discord.com", "reddit": "reddit.com",
        "twitch": "twitch.tv", "paypal": "paypal.com", "stripe": "stripe.com", "binance": "binance.com",
        "coinbase": "coinbase.com", "kraken": "kraken.com", "cloudflare": "cloudflare.com", "atlassian": "atlassian.com",
        "jira": "atlassian.com", "notion": "notion.so", "proton": "proton.me", "protonmail": "proton.me",
        "epic games": "epicgames.com", "steam": "steampowered.com", "nintendo": "nintendo.com", "sony": "sony.com",
        "playstation": "playstation.com", "adobe": "adobe.com", "salesforce": "salesforce.com", "shopify": "shopify.com",
        "wordpress": "wordpress.com", "heroku": "heroku.com", "digitalocean": "digitalocean.com", "openai": "openai.com",
        "anthropic": "anthropic.com", "zoom": "zoom.us", "okta": "okta.com", "bitwarden": "bitwarden.com",
        "1password": "1password.com", "revolut": "revolut.com", "n26": "n26.com", "wise": "wise.com", "bunq": "bunq.com",
        "arabic diraco": "diraco.com", "diraco": "diraco.com", "diro": "diraco.com", "authentic": "authic.org",
    ]

    /// Best guess of the service's web domain from the name in its QR code.
    static func domain(for name: String) -> String? {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty, !lower.contains("@") else { return nil }
        if let hit = known[lower] { return hit }
        if lower.contains("."), !lower.contains(" ") { return lower }
        let compact = lower.filter { $0.isLetter || $0.isNumber }
        guard compact.count >= 2 else { return nil }
        return known[compact] ?? "\(compact).com"
    }

    static func url(for domain: String, size: Int) -> URL? {
        guard let key = publishableKey,
              let host = domain.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else { return nil }
        return URL(string: "https://img.logo.dev/\(host)?token=\(key)&size=\(size)&format=png&retina=true&fallback=404")
    }
}

/// Memory + disk cache. A miss (logo.dev has no logo) is remembered too, so it isn't asked again.
actor LogoCache {
    static let shared = LogoCache()

    private let memory = NSCache<NSString, UIImage>()
    private var misses: Set<String> = []
    private var inFlight: [String: Task<UIImage?, Never>] = [:]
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
        if let running = inFlight[domain] { return await running.value }

        let task = Task<UIImage?, Never> {
            guard let url = ServiceLogos.url(for: domain, size: 128) else { return nil }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = UIImage(data: data) else { return nil }
            try? data.write(to: file, options: .atomic)
            return image
        }
        inFlight[domain] = task
        let image = await task.value
        inFlight[domain] = nil
        if let image {
            memory.setObject(image, forKey: domain as NSString)
        } else {
            misses.insert(domain)
        }
        return image
    }
}
