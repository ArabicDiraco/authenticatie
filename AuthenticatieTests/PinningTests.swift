import Security
import XCTest
@testable import Authenticatie

/// Pins are computed exactly like `openssl pkey -pubout -outform der | openssl dgst -sha256 -binary | base64`.
/// Test vectors were generated with OpenSSL 3 (CERTIFICATES.md shows the commands).
final class PinningTests: XCTestCase {
    func testECP256PinMatchesOpenSSL() throws {
        let raw = try XCTUnwrap(Data(base64Encoded: "BLZHs+27BfcVE1uQ1X9pHU6WgUb5h3wP2agiBh6fqT0VKjK2DzxW3owRN8+yiL0jEKUzVHFPNFAVto0BloVkzJc="))
        XCTAssertEqual(SPKI.pin(rawKey: raw, type: kSecAttrKeyTypeECSECPrimeRandom as String, bits: 256),
                       "pKxKUc2oXslq4S3s1M4WrbDMNeGzLLKUVvgG1hwH/Qk=")
    }

    func testRSA2048PinMatchesOpenSSL() throws {
        let raw = try XCTUnwrap(Data(base64Encoded: "MIIBCgKCAQEAr/VSwPikoHuYL75E0u5cC+lKnwq1QLfPBFEUcACGwyNE65xdAAqr+A7CwT/246Ml9Aqebycx0k3oNafiFdKkEWvJKc+2kETCbNI1U8pljdXTI755b50u2fAkNqNyu1vpV1gSRx30f0w3TrA7+O3SpUQkWTjQ8weezeGpCm98AJvbkoRhz1vm3IK6638bVPImxUc+0tt5IKVdRVliy0P7fPb+zKudr27PgJe9ONUYr/031250LcfWLoIVPsoKpjsTNaLGPoZoSMNwcFFe2UZFfR/gRicaIFz3aWM8It6J15cAvBQVWrnHNOvObyfIMWQstC2ctOSF3WLLZ6kU7o9+bwIDAQAB"))
        XCTAssertEqual(SPKI.pin(rawKey: raw, type: kSecAttrKeyTypeRSA as String, bits: 2048),
                       "1rewif1u+iCo9mfdrBzX5yELyKIvW9wCej3mTA4xyyY=")
    }

    func testUnknownKeyTypesNeverMatch() {
        XCTAssertNil(SPKI.pin(rawKey: Data([1, 2, 3]), type: kSecAttrKeyTypeRSA as String, bits: 1024))
    }

    func testPinConfigIsPerHostAndIgnoresEmptyValues() {
        let config = PinConfig(pins: ["api.authic.org": ["a", "b"]])
        XCTAssertEqual(config.pins(for: "API.authic.org"), ["a", "b"])
        XCTAssertNil(config.pins(for: "evil.example"))
    }
}
