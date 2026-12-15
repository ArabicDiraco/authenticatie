import XCTest
@testable import Authenticatie

/// EU wallet links are recognised from QR codes and other apps, and nothing else is.
final class WalletLinkTests: XCTestCase {
    func testCredentialOffer() {
        let offer = "openid-credential-offer://?credential_offer_uri=https%3A%2F%2Fissuer.eudiw.dev%2Foffer%2F123"
        XCTAssertEqual(WalletLink(string: offer), .credentialOffer(offer))
        let inline = "openid-credential-offer://?credential_offer=%7B%22credential_issuer%22%3A%22https%3A%2F%2Fissuer.eudiw.dev%22%7D"
        XCTAssertEqual(WalletLink(string: inline), .credentialOffer(inline))
    }

    func testPresentationRequests() {
        for scheme in ["openid4vp", "eudi-openid4vp", "mdoc-openid4vp", "haip-vp"] {
            let link = "\(scheme)://?client_id=x509_san_dns%3Averifier.eudiw.dev&request_uri=https%3A%2F%2Fverifier.eudiw.dev%2Fr%2F1"
            XCTAssertEqual(WalletLink(string: link), .presentation(link), scheme)
        }
    }

    func testHttpsLinks() {
        XCTAssertEqual(WalletLink(string: "https://issuer.example/offer?credential_offer_uri=https%3A%2F%2Fa"),
                       .credentialOffer("https://issuer.example/offer?credential_offer_uri=https%3A%2F%2Fa"))
        XCTAssertEqual(WalletLink(string: "https://verifier.example/vp?client_id=a&request_uri=https%3A%2F%2Fb"),
                       .presentation("https://verifier.example/vp?client_id=a&request_uri=https%3A%2F%2Fb"))
    }

    func testRejectsOtherCodes() {
        XCTAssertNil(WalletLink(string: "otpauth://totp/GitHub:alex?secret=JBSWY3DPEHPK3PXP&issuer=GitHub"))
        XCTAssertNil(WalletLink(string: "https://id.authic.org/Kx6H06TdtoxjPsVV/id/token/K7Q4M2"))
        XCTAssertNil(WalletLink(string: "https://example.com/?q=1"))
        XCTAssertNil(WalletLink(string: "openid4vp://"))
        XCTAssertNil(WalletLink(string: "openid-credential-offer://?foo=bar"))
        XCTAssertNil(WalletLink(string: "openid4vp://?request_uri=" + String(repeating: "a", count: 9000)))
    }
}
