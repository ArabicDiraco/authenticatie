import XCTest
@testable import Authenticatie

/// The app only uses passkey challenges for authic.org and sends answers in WebAuthn JSON.
final class PasskeyChallengeTests: XCTestCase {
    private func options(_ json: String) throws -> PasskeyOptionsJSON {
        try JSONDecoder().decode(PasskeyOptionsJSON.self, from: Data(json.utf8))
    }

    func testBase64URLRoundTrips() {
        let bytes = Data([0xFB, 0xFF, 0x00, 0x3E, 0x3F])
        let encoded = bytes.webAuthnBase64URL()
        XCTAssertFalse(encoded.contains("+") || encoded.contains("/") || encoded.contains("="))
        XCTAssertEqual(Data(webAuthnBase64URL: encoded), bytes)
    }

    func testSignInChallengeReadsTheServerOptions() throws {
        let o = try options(#"{"challenge":"AQID","rpId":"authic.org","allowCredentials":[{"type":"public-key","id":"BAU"}],"userVerification":"required"}"#)
        let challenge = try XCTUnwrap(PasskeySignInChallenge(ticket: "t", options: o))
        XCTAssertEqual(challenge.challenge, Data([1, 2, 3]))
        XCTAssertEqual(challenge.allowedCredentialIDs, [Data([4, 5])])
    }

    func testAChallengeForAnotherSiteIsRefused() throws {
        let o = try options(#"{"challenge":"AQID","rpId":"evil.example"}"#)
        XCTAssertNil(PasskeySignInChallenge(ticket: "t", options: o))
    }

    func testRegistrationNeedsAUserAndOurSite() throws {
        let good = try options(#"{"challenge":"AQID","rp":{"id":"authic.org","name":"AUTHENTIC"},"user":{"id":"CQo","name":"a@b.nl","displayName":"a@b.nl"}}"#)
        let challenge = try XCTUnwrap(PasskeyRegistrationChallenge(ceremonyId: "c", options: good))
        XCTAssertEqual(challenge.userID, Data([9, 10]))
        XCTAssertEqual(challenge.userName, "a@b.nl")

        let noUser = try options(#"{"challenge":"AQID","rp":{"id":"authic.org"}}"#)
        XCTAssertNil(PasskeyRegistrationChallenge(ceremonyId: "c", options: noUser))
    }

    func testAssertionEncodesAsWebAuthnJSON() throws {
        let a = PasskeyAssertion(id: "AQ", rawId: "AQ",
                                 response: .init(authenticatorData: "x", clientDataJSON: "y", signature: "z", userHandle: "u"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as? [String: Any])
        XCTAssertEqual(json["type"] as? String, "public-key")
        XCTAssertEqual((json["response"] as? [String: Any])?["signature"] as? String, "z")
        XCTAssertNotNil(json["clientExtensionResults"])
    }
}
