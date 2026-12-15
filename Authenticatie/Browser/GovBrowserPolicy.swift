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
        /// Allowed domain: the site itself and its subdomains.
        let domain: String
        let start: URL
        /// ISO 3166-1 alpha-2 country, or "EU" for European Union services.
        let country: String
        var id: String { domain + start.path }
        /// Short address shown under the name, e.g. "digid.nl".
        var shortURL: String {
            let host = start.host ?? domain
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
    }

    struct Country: Identifiable, Hashable, Sendable {
        let code: String
        let name: String
        var id: String { code }
        /// Regional-indicator flag; the EU has its own flag emoji.
        var flag: String {
            code.unicodeScalars.compactMap { Unicode.Scalar(127_397 + $0.value) }.map(String.init).joined()
        }
    }

    private static func site(_ country: String, _ name: String, _ detail: String, _ domain: String, _ start: String) -> Site {
        Site(name: name, detail: detail, domain: domain, start: URL(string: start)!, country: country)
    }

    /// Official government sign-in and service portals. Domains are owned by the government (or the
    /// EU) of that country. Some sign-in methods send you on to a separate identity provider (a bank,
    /// itsme, BankID, a SPID provider): those sites are NOT on this list and stay blocked until each is
    /// reviewed and added. Every entry must be tested on a real iPhone before release.
    static let sites: [Site] = [
        // Netherlands
        site("NL", "DigiD", "Sign in to the Dutch government", "digid.nl", "https://www.digid.nl"),
        site("NL", "MijnOverheid", "Your messages and personal data", "overheid.nl", "https://mijn.overheid.nl"),
        site("NL", "Belastingdienst", "Taxes and benefits", "belastingdienst.nl", "https://www.belastingdienst.nl"),
        site("NL", "UWV", "Work and income", "uwv.nl", "https://www.uwv.nl"),
        site("NL", "DUO", "Education and student finance", "duo.nl", "https://duo.nl"),
        site("NL", "SVB", "State pension and child benefit", "svb.nl", "https://www.svb.nl"),
        site("NL", "Rijksoverheid", "Government information", "rijksoverheid.nl", "https://www.rijksoverheid.nl"),
        site("NL", "eHerkenning", "Sign in for businesses", "eherkenning.nl", "https://www.eherkenning.nl"),
        // Belgium
        site("BE", "My Belgium", "Federal sign-in (CSAM) and your data", "belgium.be", "https://my.belgium.be"),
        // Germany
        site("DE", "BundID", "Federal citizen account", "id.bund.de", "https://id.bund.de"),
        site("DE", "ELSTER", "Tax returns", "elster.de", "https://www.elster.de"),
        // France
        site("FR", "FranceConnect", "Sign in to French public services", "franceconnect.gouv.fr", "https://franceconnect.gouv.fr"),
        site("FR", "impots.gouv.fr", "Taxes", "impots.gouv.fr", "https://www.impots.gouv.fr"),
        // Luxembourg
        site("LU", "MyGuichet.lu", "Luxembourg public services", "public.lu", "https://guichet.public.lu"),
        // Austria
        site("AT", "oesterreich.gv.at", "ID Austria and public services", "oesterreich.gv.at", "https://www.oesterreich.gv.at"),
        // Spain
        site("ES", "Cl@ve", "Sign in to Spanish public services", "clave.gob.es", "https://clave.gob.es"),
        // Italy
        site("IT", "Agenzia Entrate", "Taxes", "agenziaentrate.gov.it", "https://www.agenziaentrate.gov.it"),
        site("IT", "INPS", "Social security and pensions", "inps.it", "https://www.inps.it"),
        // Portugal
        site("PT", "Autenticação.gov", "Sign in to Portuguese public services", "autenticacao.gov.pt", "https://www.autenticacao.gov.pt"),
        site("PT", "ePortugal", "Public services portal", "eportugal.gov.pt", "https://eportugal.gov.pt"),
        // Ireland
        site("IE", "MyGovID", "Irish public services sign-in", "mygovid.ie", "https://www.mygovid.ie"),
        // Denmark
        site("DK", "MitID", "Danish digital ID", "mitid.dk", "https://www.mitid.dk"),
        site("DK", "borger.dk", "Danish public services", "borger.dk", "https://www.borger.dk"),
        // Sweden
        site("SE", "Skatteverket", "Taxes and population register", "skatteverket.se", "https://www.skatteverket.se"),
        // Finland
        site("FI", "Suomi.fi", "Finnish public services and e-identification", "suomi.fi", "https://www.suomi.fi"),
        // Estonia
        site("EE", "eesti.ee", "Estonian state portal", "eesti.ee", "https://www.eesti.ee"),
        // Poland
        site("PL", "gov.pl", "Polish public services (login.gov.pl)", "gov.pl", "https://www.gov.pl"),
        // Czechia
        site("CZ", "Identita občana", "Czech citizen identity", "identitaobcana.cz", "https://www.identitaobcana.cz"),
        site("CZ", "Portál občana", "Czech citizen portal", "gov.cz", "https://portal.gov.cz"),
        // Greece
        site("GR", "gov.gr", "Greek public services", "gov.gr", "https://www.gov.gr"),
        // European Union
        site("EU", "EU Login", "European Commission services", "europa.eu", "https://webgate.ec.europa.eu/cas"),
    ]

    static let countryNames: [String: String] = [
        "NL": "Netherlands", "BE": "Belgium", "DE": "Germany", "FR": "France", "LU": "Luxembourg", "AT": "Austria",
        "ES": "Spain", "IT": "Italy", "PT": "Portugal", "IE": "Ireland", "DK": "Denmark", "SE": "Sweden",
        "FI": "Finland", "EE": "Estonia", "PL": "Poland", "CZ": "Czechia", "GR": "Greece", "EU": "European Union",
    ]

    /// Countries in list order (as they first appear in `sites`).
    static let countries: [Country] = {
        var seen = Set<String>()
        return sites.compactMap { site in
            guard seen.insert(site.country).inserted else { return nil }
            return Country(code: site.country, name: countryNames[site.country] ?? site.country)
        }
    }()

    /// The listed site a page belongs to (longest matching domain), for the address bar.
    static func site(forHost host: String?) -> Site? {
        guard let host = host?.lowercased() else { return nil }
        return sites.filter { host == $0.domain || host.hasSuffix("." + $0.domain) }
            .max { $0.domain.count < $1.domain.count }
    }

    /// Schemes that never leave the browser as "another app".
    private static let webSchemes: Set<String> = ["http", "https", "about", "data", "blob", "javascript", "file", "ftp", "ws", "wss"]

    /// A link a government page uses to hand sign-in to an app (DigiD app, MitID, ID Austria, …).
    /// Only a custom scheme qualifies; the user confirms before iOS opens it.
    static func isAppLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), !scheme.isEmpty else { return false }
        return !webSchemes.contains(scheme) && !["tel", "sms", "mailto", "facetime", "facetime-audio"].contains(scheme)
    }

    static func sites(in country: String) -> [Site] { sites.filter { $0.country == country } }

    /// The device's region if it has sites, else the Netherlands.
    static var defaultCountry: String {
        let region = Locale.current.region?.identifier ?? "NL"
        return countries.contains { $0.code == region } ? region : "NL"
    }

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
        return sites.filter {
            $0.name.lowercased().contains(q) || $0.domain.contains(q) || $0.detail.lowercased().contains(q)
                || (countryNames[$0.country]?.lowercased().contains(q) ?? false)
        }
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
