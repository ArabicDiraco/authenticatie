import XCTest
@testable import Authenticatie

/// The AUTHENTIC Dot Code reader against a code made by the reference encoder
/// (sdk/dotcode/authentic-dotcode.js), so the app and the web pages can't drift apart.
final class DotCodeTests: XCTestCase {
    /// `encode({ id, token, code })` from the reference encoder: one character per data cell, 1 = dark.
    static let vector = [
        "11111111111101010010011101000110001010100011100000111110001010100001110101",
        "11011000111111100100000110001110001011100000001000010011000010100010111111",
        "01000100101011101001111101111011011000101011001100010000011111011110111101",
        "10010100101001100001110010011010110100000010000101011100101001111110011001",
        "01110110010100101110010101010101010100010111110111000001011001110001111000",
        "01001111101001100100101110011011110101111000111010111000011100010000010111",
        "10100100111011001101110111000101110111010110100000000011101000001001000001",
        "00111011001000110010000100100000101000010001000110011101111011111000010010",
        "10100100010111011110000010000010111101001100111101000101000000000011110100",
        "01110100011111110001101001111101011001000101110110011111000001001011000000",
        "00011001100010001001011110011001010001101110010101010111001110111100000000",
        "10011101011011011100010000111100110000111110101000111001110011010100101100",
        "1101110000010011100101101010011100101001101000000110001",
    ].joined()

    static let login = DotCode.Login(
        id: "3f2504e0-4f89-41d3-9a0c-0305e82c3301",
        token: "q2Fv8x1N7d9Jp0Lr4Tt6Uy3Wz5Ab8Cd1Ef2Gh4Ij6Kk",
        code: "K7Q4M2"
    )

    private var bits: [UInt8] { Self.vector.map { $0 == "1" ? 1 : 0 } }

    func testLayoutMatchesTheReference() {
        XCTAssertEqual(DotCode.layout.count, 943)
        XCTAssertEqual(DotCode.layout.totalBytes, 117)
        XCTAssertEqual(DotCode.layout.ecBytes, 64)
        XCTAssertEqual(DotCode.layout.stride, 582)
        XCTAssertEqual(bits.count, DotCode.layout.count)
        // Dot positions on the rings, as the reference encoder places them.
        let cells = DotCode.layout.cells
        XCTAssertEqual(cells[0].0, 0, accuracy: 1e-9)
        XCTAssertEqual(cells[0].1, -4.2, accuracy: 1e-9)
        XCTAssertEqual(cells[500].0, -10.649440277182666, accuracy: 1e-9)
        XCTAssertEqual(cells[500].1, 7.490648956046436, accuracy: 1e-9)
        XCTAssertEqual(cells[942].0, -0.4989008764499112, accuracy: 1e-9)
        XCTAssertEqual(cells[942].1, -18.89341414132124, accuracy: 1e-9)
    }

    func testReadsTheReferenceCode() {
        XCTAssertEqual(DotCode.decodeBits(bits), Self.login)
    }

    func testCorrectsMisreadCells() {
        var damaged = bits
        // 30 misread cells touch at most 30 bytes: the 64 error-correction bytes fix up to 32.
        for i in stride(from: 3, to: 943, by: 32) { damaged[i] ^= 1 }
        XCTAssertEqual(DotCode.decodeBits(damaged), Self.login)
    }

    func testRefusesAnotherVersion() {
        var bytes = [UInt8](repeating: 0, count: DotCode.payloadBytes)
        bytes[0] = 2
        XCTAssertNil(DotCode.unpack(bytes))
    }

    func testBuildsTheLoginLink() {
        let link = Self.login.appLink { id, token, code in "hash-of-\(code)" }
        XCTAssertEqual(link, "authentic://login/hash-of-K7Q4M2/\(Self.login.id)/\(Self.login.token)/K7Q4M2")
    }

    func testFindsNothingInABlankFrame() {
        XCTAssertNil(DotCode.read(gray: [UInt8](repeating: 230, count: 320 * 240), width: 320, height: 240))
    }
}
