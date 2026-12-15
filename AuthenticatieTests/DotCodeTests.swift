import XCTest
@testable import Authenticatie

/// The AUTHENTIC Dot Code reader against a code made by the reference encoder
/// (sdk/dotcode/authentic-dotcode.js), so the app and the web pages can't drift apart.
final class DotCodeTests: XCTestCase {
    /// `encode({ id, token, code })` from the reference encoder: one character per data cell, 1 = dark.
    static let vector = [
        "10000111101101011000011110000111101010100011101110111100001100100001000101",
        "11011000001011100010000001001110111011100000000100010011000010100010001111",
        "01010100010011100011111000111001011000001011011100011100011100011111101101",
        "01100101010001100001110111011101110100010010010001011100101000011111101000",
        "10010100000100100110011111010000110100100110010111011101010001110001111000",
        "01101101101001010000110010011011110100001000001010100000010011010110010110",
        "11100111011010110101110011000000110101110111111000110011101101001001100001",
        "00111000111001011010110100100010101101010001010110011101101101111011110010",
        "10100010110111111110011110010010111011001101001101111001010010001100110100",
        "00110000111100010001000101101001011101000110110111011111001111000100000001",
        "10011101100000111001101110010011010101101101110101100111111010110110000101",
        "00010100011011011100101000111100111110111011101000101001010111010110101111",
        "1101001000010101100011001010001101010001110010000000001",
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
        bytes[0] = 1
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
