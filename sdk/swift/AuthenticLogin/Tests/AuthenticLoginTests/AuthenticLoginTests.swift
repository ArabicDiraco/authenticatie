import XCTest
@testable import AuthenticLogin

final class AuthenticLoginTests: XCTestCase {
    func testOnlyAuthenticLoginLinksAreOpened() {
        XCTAssertTrue(AuthenticLink.isAuthenticAppLink(URL(string: "authentic://login/h/i/t/c")!))
        XCTAssertFalse(AuthenticLink.isAuthenticAppLink(URL(string: "https://evil.example/login")!))
        XCTAssertFalse(AuthenticLink.isAuthenticAppLink(URL(string: "authentic://settings")!))
    }

    func testReturnHint() {
        let url = URL(string: "diro://authentic/return?authentic_request=3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d&authentic_status=approved")!
        XCTAssertEqual(AuthenticLink.returnHint(from: url),
                       .init(requestId: "3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d", status: "approved"))
        XCTAssertNil(AuthenticLink.returnHint(from: URL(string: "diro://authentic/return?authentic_request=x&authentic_status=approved")!))
        XCTAssertNil(AuthenticLink.returnHint(from: URL(string: "diro://home")!))
    }

    func testParsesServerDates() {
        XCTAssertNotNil(AuthenticLink.parseDate("2026-12-15T08:02:00.1234567+00:00"))
        XCTAssertNotNil(AuthenticLink.parseDate("2026-12-15T08:02:00Z"))
        XCTAssertNil(AuthenticLink.parseDate("tomorrow"))
    }
}
