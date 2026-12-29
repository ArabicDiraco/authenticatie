import XCTest
@testable import Authenticatie

final class LicensesTests: XCTestCase {
    func testEveryPackageHasItsLicenceText() {
        let licenses = OpenSourceLicenses.bundled
        XCTAssertTrue(licenses.packages.contains { $0.name == "EudiWalletKit" })
        for package in licenses.packages {
            let texts = licenses.texts(for: package)
            XCTAssertEqual(texts.count, package.notice == nil ? 1 : 2, package.name)
            XCTAssertFalse(texts.contains(where: \.isEmpty), package.name)
        }
    }
}
