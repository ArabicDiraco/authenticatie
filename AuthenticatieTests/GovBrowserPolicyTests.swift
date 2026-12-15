import XCTest
@testable import Authenticatie

/// The Secure Browser opens government sites over HTTPS only, and nothing that only looks like one.
final class GovBrowserPolicyTests: XCTestCase {
    private func allowed(_ s: String) -> Bool { GovBrowserPolicy.isAllowed(URL(string: s)!) }

    func testGovernmentSitesAndSubdomainsAreAllowed() {
        XCTAssertTrue(allowed("https://digid.nl"))
        XCTAssertTrue(allowed("https://www.digid.nl/inloggen"))
        XCTAssertTrue(allowed("https://mijn.overheid.nl/"))
        XCTAssertTrue(allowed("https://WEBGATE.EC.EUROPA.EU/cas"))
        XCTAssertTrue(allowed("https://www.digid.nl:443/"))
    }

    func testLookalikesAndOtherSitesAreBlocked() {
        XCTAssertFalse(allowed("https://digid.nl.evil.com"))
        XCTAssertFalse(allowed("https://evildigid.nl"))
        XCTAssertFalse(allowed("https://digid-nl.com"))
        XCTAssertFalse(allowed("https://www.google.com"))
        XCTAssertFalse(allowed("https://digid.nl@evil.com"))
        XCTAssertFalse(allowed("https://user:pw@digid.nl"))
    }

    func testOnlyHTTPSOnTheDefaultPort() {
        XCTAssertFalse(allowed("http://digid.nl"))
        XCTAssertFalse(allowed("https://digid.nl:8443"))
        XCTAssertFalse(allowed("javascript:alert(1)"))
        XCTAssertFalse(allowed("file:///etc/passwd"))
        XCTAssertFalse(allowed("data:text/html,hi"))
    }

    func testTypedInput() {
        XCTAssertEqual(GovBrowserPolicy.url(fromInput: " digid.nl ")?.absoluteString, "https://digid.nl")
        XCTAssertNil(GovBrowserPolicy.url(fromInput: "google.com"))
        XCTAssertNil(GovBrowserPolicy.url(fromInput: "http://digid.nl"))
        XCTAssertNil(GovBrowserPolicy.url(fromInput: "how to pay tax"))
        XCTAssertEqual(GovBrowserPolicy.matchingSites("belasting").map(\.name), ["Belastingdienst"])
    }

    func testContentRulesBlockEverythingThenAllowOnlyTheList() throws {
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(GovBrowserPolicy.contentRuleListJSON.utf8)) as? [[String: Any]])
        let first = try XCTUnwrap(rules.first?["action"] as? [String: String])
        XCTAssertEqual(first["type"], "block")
        XCTAssertEqual(rules.count, 3 + GovBrowserPolicy.allowedDomains.count + 1)

        let filter = try NSRegularExpression(pattern: GovBrowserPolicy.urlFilter(for: "digid.nl"))
        func matches(_ s: String) -> Bool { filter.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
        XCTAssertTrue(matches("https://digid.nl/"))
        XCTAssertTrue(matches("https://static.digid.nl/app.js"))
        XCTAssertFalse(matches("https://digid.nl.evil.com/"))
        XCTAssertFalse(matches("https://evildigid.nl/"))
        XCTAssertFalse(matches("https://evil.com/?u=https://digid.nl/"))
        XCTAssertFalse(matches("http://digid.nl/"))
    }

    func testEUCountriesAreListedWithTheirOwnDomains() {
        XCTAssertEqual(GovBrowserPolicy.countries.first?.code, "NL")
        XCTAssertTrue(GovBrowserPolicy.countries.contains { $0.code == "DE" })
        XCTAssertEqual(GovBrowserPolicy.countries.last?.code, "EU")
        for country in GovBrowserPolicy.countries {
            XCTAssertNotNil(GovBrowserPolicy.countryNames[country.code], country.code)
            XCTAssertFalse(GovBrowserPolicy.sites(in: country.code).isEmpty, country.code)
        }
        for site in GovBrowserPolicy.sites {
            // Every start page is itself allowed, so tapping a row always opens.
            XCTAssertTrue(GovBrowserPolicy.isAllowed(site.start), site.name)
            XCTAssertFalse(site.shortURL.hasPrefix("www."), site.name)
        }
        XCTAssertTrue(allowed("https://id.bund.de/de"))
        XCTAssertTrue(allowed("https://franceconnect.gouv.fr/"))
        XCTAssertTrue(allowed("https://login.gov.pl/"))
        XCTAssertFalse(allowed("https://bund.de.example.com/"))
        XCTAssertFalse(allowed("https://www.bund.de/"))  // only id.bund.de is listed
        XCTAssertEqual(GovBrowserPolicy.sites(in: "NL").first?.shortURL, "digid.nl")
        XCTAssertEqual(Set(GovBrowserPolicy.allowedDomains).count, GovBrowserPolicy.allowedDomains.count)
    }

    func testCountryNamesAreSearchable() {
        XCTAssertTrue(GovBrowserPolicy.matchingSites("germany").contains { $0.name == "BundID" })
        XCTAssertEqual(GovBrowserPolicy.countries.first { $0.code == "NL" }?.flag, "\u{1F1F3}\u{1F1F1}")
    }

    func testAddressBarFindsTheMostSpecificSite() {
        XCTAssertEqual(GovBrowserPolicy.site(forHost: "www.digid.nl")?.name, "DigiD")
        XCTAssertEqual(GovBrowserPolicy.site(forHost: "mijn.overheid.nl")?.name, "MijnOverheid")
        XCTAssertEqual(GovBrowserPolicy.site(forHost: "eid.oesterreich.gv.at")?.country, "AT")
        XCTAssertNil(GovBrowserPolicy.site(forHost: "evil.com"))
        XCTAssertNil(GovBrowserPolicy.site(forHost: nil))
    }

    func testOnlyCustomSchemesCountAsAppLinks() {
        XCTAssertTrue(GovBrowserPolicy.isAppLink(URL(string: "digid-app://login?code=1")!))
        XCTAssertTrue(GovBrowserPolicy.isAppLink(URL(string: "mitid://auth")!))
        XCTAssertFalse(GovBrowserPolicy.isAppLink(URL(string: "https://evil.com")!))
        XCTAssertFalse(GovBrowserPolicy.isAppLink(URL(string: "http://digid.nl")!))
        XCTAssertFalse(GovBrowserPolicy.isAppLink(URL(string: "javascript:alert(1)")!))
        XCTAssertFalse(GovBrowserPolicy.isAppLink(URL(string: "file:///etc/passwd")!))
        XCTAssertFalse(GovBrowserPolicy.isAppLink(URL(string: "tel:+31600000000")!))
    }
}
