import Foundation
import XCTest
@testable import Authenticatie

/// Scanning DIRACO's sign-in code and answering it: which links are opened, and which server
/// answers end as which error. Never "approved" unless the server says so for this decision.
final class DiracoSignInTests: XCTestCase {
    private let id = "3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d"
    private let token = "kQ9vX2mZ7pL4nR8sT1wY6bC3dF5gH0jKaE-_uVxZ"
    private let code = "K7Q4M2"
    private let linkHash = "Kx6H06TdtoxjPsVV"
    private var path: String { "\(linkHash)/\(id)/\(token)/\(code)" }

    // MARK: Hosts

    func testOnlyTheOfficialHostOpensTheApproval() {
        XCTAssertNotNil(LoginLink(string: "https://id.authic.org/\(path)"))
        XCTAssertNotNil(LoginLink(string: "authentic://login/\(path)"))
        for foreign in [
            "https://id.authic.org.evil.com/\(path)",
            "https://evil.com/\(path)",
            "https://diraco.com/\(path)",
            "https://authic.org/\(path)",
            "https://id-authic.org/\(path)",
            "https://xn--id-uthic-4ra.org/\(path)",
            "http://id.authic.org/\(path)",
            "https://id.authic.org:8443/\(path)",
            "https://user@id.authic.org/\(path)",
            "https://id.authic.org/\(path)?next=https://evil.com",
            "https://id.authic.org/\(path)#x",
            "authentic://evil/\(path)",
            "javascript://id.authic.org/\(path)",
        ] {
            XCTAssertNil(LoginLink(string: foreign), foreign)
        }
    }

    func testWrongHostGetsAClearMessageAndIsNeverOpened() {
        XCTAssertEqual(ScanRejection(payload: "https://evil.com/\(path)"), .foreignSignIn(host: "evil.com"))
        XCTAssertEqual(ScanRejection(payload: "https://id.authic.org.evil.com/\(path)"), .foreignSignIn(host: "id.authic.org.evil.com"))
        XCTAssertEqual(ScanRejection(payload: "https://authic-login.example/x"), .foreignSignIn(host: "authic-login.example"))
        XCTAssertEqual(ScanRejection(payload: "http://id.authic.org/\(path)"), .insecureSignIn)
        XCTAssertEqual(ScanRejection(payload: "https://id.authic.org/\(linkHash)/\(id)/\(token)/K7Q4M3"), .damagedSignIn)
        XCTAssertEqual(ScanRejection(payload: "https://www.example.com/menu"), .otherLink(host: "www.example.com"))
        XCTAssertEqual(ScanRejection(payload: "tel:+31600000000"), .otherLink(host: "tel"))
        XCTAssertEqual(ScanRejection(payload: "Hello"), .notACode)
        XCTAssertTrue(ScanRejection(payload: "https://evil.com/\(path)").message.contains("evil.com"))
        XCTAssertTrue(ScanRejection(payload: "https://evil.com/\(path)").message.contains("not opened"))
    }

    // MARK: Server answers

    func testServerAnswersMapToTheRightError() {
        XCTAssertNil(LoginApprovalError.forResponse(status: 200, problemCode: nil))
        XCTAssertEqual(LoginApprovalError.forResponse(status: 404, problemCode: "login_request_not_found"), .notFound)
        XCTAssertEqual(LoginApprovalError.forResponse(status: 410, problemCode: "login_request_expired"), .expired)
        XCTAssertEqual(LoginApprovalError.forResponse(status: 409, problemCode: "login_request_decided"), .alreadyAnswered)
        XCTAssertEqual(LoginApprovalError.forResponse(status: 409, problemCode: "login_request_claimed"), .claimedElsewhere)
        XCTAssertEqual(LoginApprovalError.forResponse(status: 400, problemCode: "invalid_signature"), .rejectedSignature)
        XCTAssertEqual(LoginApprovalError.forResponse(status: 400, problemCode: "unknown_device_key"), .needsRebind)
        XCTAssertEqual(LoginApprovalError.forResponse(status: 403, problemCode: "device_too_new", problemDetail: "Wait"), .deviceTooNew("Wait"))
        XCTAssertEqual(LoginApprovalError.forResponse(status: 403, problemCode: "account_flagged", problemDetail: "Paused"), .accountFlagged("Paused"))
        XCTAssertNotNil(LoginApprovalError.forResponse(status: 403, problemCode: "account_flagged")?.errorDescription)
        XCTAssertNil(LoginApprovalError.forResponse(status: 500, problemCode: nil), "unknown: general server error")
    }

    func testExpiredRequestIsAnError() throws {
        XCTAssertThrowsError(try ApprovalState.checkOpen(details(status: "expired"))) {
            XCTAssertEqual($0 as? LoginApprovalError, .expired)
        }
    }

    /// Scanning a code that was already approved must not show "You're logged in" again.
    func testUsedRequestIsAnErrorNotARepeatOfTheResult() throws {
        for status in ["approved", "rejected"] {
            XCTAssertThrowsError(try ApprovalState.checkOpen(details(status: status)), status) {
                XCTAssertEqual($0 as? LoginApprovalError, .alreadyAnswered)
            }
        }
        XCTAssertThrowsError(try ApprovalState.checkOpen(details(status: "something-new")))
        XCTAssertNoThrow(try ApprovalState.checkOpen(details(status: "claimed")))
        XCTAssertNoThrow(try ApprovalState.checkOpen(details(status: "pending")))
    }

    /// A second approval of the same request: the server answers 409, the app shows an error.
    func testDoubleApprovalIsAnError() {
        XCTAssertEqual(LoginApprovalError.forResponse(status: 409, problemCode: "login_request_decided"), .alreadyAnswered)
        XCTAssertNotNil(LoginApprovalError.alreadyAnswered.errorDescription)
    }

    func testRejectionIsNeverShownAsApproval() throws {
        XCTAssertNoThrow(try ApprovalState.checkDecided(details(status: "rejected"), as: .reject))
        XCTAssertNoThrow(try ApprovalState.checkDecided(details(status: "approved"), as: .approve))
        // Anything but exactly the outcome asked for is an error, never "Verified".
        for status in ["rejected", "claimed", "expired", "pending"] {
            XCTAssertThrowsError(try ApprovalState.checkDecided(details(status: status), as: .approve), status) {
                XCTAssertEqual($0 as? LoginApprovalError, .unexpectedAnswer)
            }
        }
        XCTAssertThrowsError(try ApprovalState.checkDecided(details(status: "approved"), as: .reject))
    }

    func testApprovalSignatureIsBoundToThisRequest() throws {
        let a = try details(status: "claimed")
        let payload = ApprovalPayload.make(a, decision: .approve)
        XCTAssertTrue(payload.contains("id=\(id)"))
        XCTAssertTrue(payload.contains("client=diraco-web"))
        XCTAssertTrue(payload.contains("code=K7Q4M2"))
        XCTAssertTrue(payload.contains("challenge=c2lnbi1tZQ"))
        XCTAssertNotEqual(payload, ApprovalPayload.make(a, decision: .reject))
    }

    // MARK: What the screen shows

    func testScreenShowsServiceCodeDeviceAndLocation() throws {
        let d = try details(status: "claimed",
                            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                            location: "Amsterdam, NL")
        XCTAssertEqual(d.clientName, "DIRACO")
        XCTAssertEqual(d.displayCode, "K7Q-4M2")
        XCTAssertEqual(d.requesterDevice, "Chrome on macOS")
        XCTAssertEqual(d.requesterLocation, "Amsterdam, NL")
        XCTAssertEqual(d.expiresAt.timeIntervalSince(d.createdAt), 120)
    }

    func testDescribesCommonBrowsers() {
        XCTAssertEqual(RequesterDevice.describe("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0"), "Edge on Windows")
        XCTAssertEqual(RequesterDevice.describe("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_2) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Safari/605.1.15"), "Safari on macOS")
        XCTAssertEqual(RequesterDevice.describe("Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0"), "Firefox on Linux")
        XCTAssertEqual(RequesterDevice.describe("Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1"), "Safari on iPhone")
        XCTAssertEqual(RequesterDevice.describe("Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36"), "Chrome on Android")
        XCTAssertNil(RequesterDevice.describe(nil))
        XCTAssertNil(RequesterDevice.describe("  "))
    }

    // MARK: Helpers

    private func details(status: String, userAgent: String? = nil, location: String? = nil) throws -> LoginRequestDetails {
        let ua = userAgent.map { "\"\($0)\"" } ?? "null"
        let loc = location.map { "\"\($0)\"" } ?? "null"
        let json = """
        {"id":"\(id)","clientId":"diraco-web","clientName":"DIRACO","clientDomain":"diraco.com","channel":"qr",
         "code":"K7Q4M2","displayCode":"K7Q-4M2","challenge":"c2lnbi1tZQ",
         "createdAt":"2026-12-15T08:00:00Z","expiresAt":"2026-12-15T08:02:00Z",
         "requesterIp":"203.0.113.9","requesterUserAgent":\(ua),"requesterLocation":\(loc),
         "transaction":null,"returnUrl":null,"status":"\(status)"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LoginRequestDetails.self, from: Data(json.utf8))
    }
}
