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
}
