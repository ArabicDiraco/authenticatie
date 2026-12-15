import Foundation

/// Rules for the Secure Browser: it opens government sign-in sites only, over HTTPS, nothing else.
///
/// Two locks enforce this list:
/// 1. Navigation: every page and frame load is checked with `isAllowed(_:)` (`SecureBrowserModel`).
/// 2. Content rules: WebKit blocks every sub-resource (scripts, images, trackers, fetch/XHR) that
///    isn't on an allowed domain (`contentRuleListJSON`). Third-party cookies are blocked as well.
///
/// Changing `allowedDomains` widens what the browser can reach: only with a security review.
enum GovBrowserPolicy {
    struct Site: Identifiable, Hashable, Sendable {
        let name: String
        let detail: String
        let domain: String
        let start: URL
        var id: String { domain + start.path }
    }

    /// Start page tiles.
    static let sites: [Site] = [
        Site(name: "DigiD", detail: "Sign in to the Dutch government", domain: "digid.nl", start: URL(string: "https://www.digid.nl")!),
        Site(name: "MijnOverheid", detail: "Your messages and personal data", domain: "overheid.nl", start: URL(string: "https://mijn.overheid.nl")!),
        Site(name: "Belastingdienst", detail: "Taxes and benefits", domain: "belastingdienst.nl", start: URL(string: "https://www.belastingdienst.nl")!),
        Site(name: "UWV", detail: "Work and income", domain: "uwv.nl", start: URL(string: "https://www.uwv.nl")!),
        Site(name: "DUO", detail: "Education and student finance", domain: "duo.nl", start: URL(string: "https://duo.nl")!),
        Site(name: "SVB", detail: "State pension and child benefit", domain: "svb.nl", start: URL(string: "https://www.svb.nl")!),
        Site(name: "Rijksoverheid", detail: "Government information", domain: "rijksoverheid.nl", start: URL(string: "https://www.rijksoverheid.nl")!),
        Site(name: "eHerkenning", detail: "Sign in for businesses", domain: "eherkenning.nl", start: URL(string: "https://www.eherkenning.nl")!),
        Site(name: "EU Login", detail: "European Commission services", domain: "europa.eu", start: URL(string: "https://webgate.ec.europa.eu/cas")!),
    ]

    /// Registrable domains the browser may load from (the domain itself and its subdomains).
    static let allowedDomains: [String] = Array(Set(sites.map(\.domain))).sorted()

    /// True only for `https://<allowed domain or subdomain>` on the default port, without user info.
    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              let host = url.host?.lowercased(), !host.isEmpty, !host.hasSuffix(".") else { return false }
        return allowedDomains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Turns what the user typed into an allowed URL, or nil. No search engine: typing a name
    /// filters the tiles instead (`matchingSites`).
    static func url(fromInput input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let candidate = text.lowercased().hasPrefix("https://") ? text : "https://" + text
        guard let url = URL(string: candidate), isAllowed(url) else { return nil }
        return url
    }

    static func matchingSites(_ query: String) -> [Site] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return sites }
        return sites.filter { $0.name.lowercased().contains(q) || $0.domain.contains(q) || $0.detail.lowercased().contains(q) }
    }

    /// WebKit content rules: block everything, then allow the listed domains over HTTPS and local
    /// `data:`/`blob:` resources (no network). WebKit regexes have no `|`, so one rule per domain.
    static var contentRuleListJSON: String {
        var rules: [[String: Any]] = [
            ["trigger": ["url-filter": ".*"], "action": ["type": "block"]],
            ["trigger": ["url-filter": "^data:"], "action": ["type": "ignore-previous-rules"]],
            ["trigger": ["url-filter": "^blob:"], "action": ["type": "ignore-previous-rules"]],
        ]
        for domain in allowedDomains {
            rules.append(["trigger": ["url-filter": urlFilter(for: domain)], "action": ["type": "ignore-previous-rules"]])
        }
        rules.append(["trigger": ["url-filter": ".*", "load-type": ["third-party"]], "action": ["type": "block-cookies"]])
        let data = try! JSONSerialization.data(withJSONObject: rules, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    /// `^https://(sub.)*domain` followed by `/` or `:`; so `digid.nl.evil.com` and `evildigid.nl` don't match.
    static func urlFilter(for domain: String) -> String {
        "^https://([^/:@]*\\.)?" + domain.replacingOccurrences(of: ".", with: "\\.") + "[/:]"
    }
}
