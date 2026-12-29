import XCTest
@testable import Authenticatie

/// The login link and the signed approval text must match the server (`ApprovalRules`) exactly.
/// Vector computed independently: base64url(SHA-256("id:token:code")), first 16 characters.
final class LoginApprovalTests: XCTestCase {
    private let id = "3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d"
    private let token = "kQ9vX2mZ7pL4nR8sT1wY6bC3dF5gH0jKaE-_uVxZ"
    private let code = "K7Q4M2"
    private let linkHash = "Kx6H06TdtoxjPsVV"

    func testHashMatchesServerFormula() {
        XCTAssertEqual(LoginLink.hash(id: id, token: token, code: code), linkHash)
    }

    func testParsesWebAndAppLinks() throws {
        let web = try XCTUnwrap(LoginLink(string: "https://id.authic.org/\(linkHash)/\(id)/\(token)/\(code)"))
        XCTAssertEqual(web.id, id)
        XCTAssertEqual(web.token, token)
        XCTAssertEqual(web.displayCode, "K7Q-4M2")
        XCTAssertEqual(LoginLink(string: "authentic://login/\(linkHash)/\(id)/\(token)/\(code)"), web)
        XCTAssertEqual(LoginLink(string: "  HTTPS://ID.AUTHIC.ORG/\(linkHash)/\(id)/\(token)/\(code)\n"), web)
    }

    func testRejectsTamperedOrForeignLinks() {
        XCTAssertNil(LoginLink(string: "https://id.authic.org/\(linkHash)/\(id)/\(token)/K7Q4M3"), "code changed")
        XCTAssertNil(LoginLink(string: "https://id.authic.org/AAAAAAAAAAAAAAAA/\(id)/\(token)/\(code)"), "hash changed")
        XCTAssertNil(LoginLink(string: "https://id.authic.org.evil.com/\(linkHash)/\(id)/\(token)/\(code)"), "other host")
        XCTAssertNil(LoginLink(string: "http://id.authic.org/\(linkHash)/\(id)/\(token)/\(code)"), "not https")
        XCTAssertNil(LoginLink(string: "https://id.authic.org/\(linkHash)/\(id)/\(token)"), "missing part")
        XCTAssertNil(LoginLink(string: "otpauth://totp/GitHub:me?secret=JBSWY3DPEHPK3PXP"))
    }

    func testPaymentPayloadIsBoundToAmountCurrencyAndRecipient() throws {
        let details = try decode(transaction: #"{"amount":"125.50","currency":"EUR","recipient":"NL91 ABNA 0417 1643 00 · J. Jansen"}"#)
        XCTAssertEqual(ApprovalPayload.make(details, decision: .approve), """
        AUTHENTIC-APPROVAL-v1
        id=\(id)
        client=diraco-web
        code=K7Q4M2
        challenge=c2lnbi1tZQ
        transaction=125.50 EUR to NL91 ABNA 0417 1643 00 · J. Jansen
        decision=approve
        """)
    }

    func testLoginPayloadWithoutTransaction() throws {
        let details = try decode(transaction: "null")
        let payload = ApprovalPayload.make(details, decision: .reject)
        XCTAssertTrue(payload.hasSuffix("transaction=none\ndecision=reject"))
        XCTAssertFalse(details.isPayment)
    }

    func testRegistrationPayload() {
        XCTAssertEqual(ApprovalPayload.registration(publicKey: Data([4, 1, 2])), "AUTHENTIC-DEVICE-KEY-v1\nBAEC")
    }

    func testApprovalActivityAppearsUnderLogins() throws {
        let json = #"{"id":7,"occurredAt":"2026-12-15T08:00:00.1234567Z","action":"login.approved","ip":"203.0.113.9","currentSession":false,"service":"Diro"}"#
        let event = try AccountSecurityAPI.decoder.decode(ActivityEvent.self, from: Data(json.utf8))
        XCTAssertEqual(event.category, .signIns)
        XCTAssertEqual(event.summary, "Approved sign-in · Diro")
        XCTAssertEqual(event.outcome.text, "Approved")
    }

    func testServiceLogoDomains() {
        // Every mapped domain was checked live against logo.dev (tools/check_logos.py).
        XCTAssertEqual(ServiceLogos.domain(for: "GitHub"), "github.com")
        XCTAssertEqual(ServiceLogos.domain(for: "GitHub, Inc."), "github.com")
        XCTAssertEqual(ServiceLogos.domain(for: "Microsoft account"), "microsoft.com")
        XCTAssertEqual(ServiceLogos.domain(for: "Amazon Web Services"), "aws.amazon.com")
        XCTAssertEqual(ServiceLogos.domain(for: "Nintendo Account"), "nintendo.com")
        XCTAssertEqual(ServiceLogos.domain(for: "Adobe ID"), "adobe.com")
        XCTAssertEqual(ServiceLogos.domain(for: "Battle.net"), "battle.net")
        XCTAssertEqual(ServiceLogos.domain(for: "Arabic Diraco"), "diraco.com")
        XCTAssertEqual(ServiceLogos.domain(for: "https://www.github.com/login"), "github.com")
        XCTAssertEqual(ServiceLogos.domain(for: "accounts.google.com"), "accounts.google.com")
        XCTAssertEqual(ServiceLogos.domain(for: "Acme Corp"), "acme.com")
        // Only the account e-mail: the company's domain, never a mail provider.
        XCTAssertEqual(ServiceLogos.domain(for: "jan@acme-corp.nl"), "acme-corp.nl")
        XCTAssertNil(ServiceLogos.domain(for: "me@gmail.com"))
        XCTAssertNil(ServiceLogos.domain(for: " "))
        XCTAssertGreaterThan(ServiceLogos.known.count, 150, "ServiceDomains.json must be in the app bundle")
        XCTAssertEqual(ServiceLogos.bundledLogos["authic.org"], "BrandAuthentic")
    }

    private func decode(transaction: String) throws -> LoginRequestDetails {
        let json = """
        {"id":"\(id)","clientId":"diraco-web","clientName":"Diro","clientDomain":"diraco.com","channel":"qr",
         "code":"K7Q4M2","displayCode":"K7Q-4M2","challenge":"c2lnbi1tZQ",
         "createdAt":"2026-12-15T08:00:00Z","expiresAt":"2026-12-15T08:02:00Z",
         "requesterIp":null,"requesterUserAgent":null,"requesterLocation":null,
         "transaction":\(transaction),"returnUrl":null,"status":"claimed"}
        """
        return try AccountSecurityAPI.decoder.decode(LoginRequestDetails.self, from: Data(json.utf8))
    }
}

final class DeviceIntegrityTests: XCTestCase {
    func testRecognisesHookingLibraries() {
        XCTAssertTrue(DeviceIntegrity.isSuspiciousLibrary("/usr/lib/frida/frida-agent.dylib"))
        XCTAssertTrue(DeviceIntegrity.isSuspiciousLibrary("/Library/MobileSubstrate/MobileSubstrate.dylib"))
        XCTAssertTrue(DeviceIntegrity.isSuspiciousLibrary("/var/jb/usr/lib/libellekit.dylib"))
        XCTAssertFalse(DeviceIntegrity.isSuspiciousLibrary("/System/Library/Frameworks/UIKit.framework/UIKit"))
        XCTAssertFalse(DeviceIntegrity.isSuspiciousLibrary("/usr/lib/libobjc.A.dylib"))
    }

    func testSimulatorIsNotFlagged() {
        #if targetEnvironment(simulator)
        XCTAssertFalse(DeviceIntegrity.isCompromised)
        #endif
    }
}
