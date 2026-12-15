import XCTest
@testable import Authenticatie

/// The AUTHENTIC Dot Code reader against a code made by the reference encoder
/// (sdk/dotcode/authentic-dotcode.js), so the app and the web pages can't drift apart.
final class DotCodeTests: XCTestCase {
    /// `encode({ id, token, code })` from the reference encoder: one character per data cell, 1 = dark.
    static let vector = [
        "10001011011101011100000001101000111001110001101101000010011110110011010010",
        "11001010001010010010000011100111101010011111100100010000011010010010101101",
        "10100000111100110001000101010010111001101011001100100111100101101110100011",
        "10100001101110110000010010010111011000001101011010010110100101001100010011",
        "11101011010001111110100111111101101101101001001001100100000100000010000101",
        "01110110000001101001010100110111101000110100110011110010011101101110110000",
        "11110001001111011011111000111001100011001001000001101110110011100100101011",
        "00110001111010010101110110111010010000111010110010110101010101001000110001",
        "00100000010011000011110010111000000100010001100111011000111100111110011101",
        "10111000101101010101101010111100001111110011010000001010010011000111110011",
        "11011000100100000011101011011011000100011010011001010110100111011100101000",
        "11010011010000000001001001100001101110011110011111010100101000000101111001",
    ].joined()

    static let login = DotCode.Login(
        id: "3f2504e0-4f89-41d3-9a0c-0305e82c3301",
        token: "q2Fv8x1N7d9Jp0Lr4Tt6Uy3Wz5Ab8Cd1Ef2Gh4Ij6Kk",
        code: "K7Q4M2"
    )

    private var bits: [UInt8] { Self.vector.map { $0 == "1" ? 1 : 0 } }

    func testLayoutMatchesTheReference() {
        XCTAssertEqual(DotCode.layout.count, 888)
        XCTAssertEqual(DotCode.layout.totalBytes, 111)
        XCTAssertEqual(DotCode.layout.ecBytes, 58)
        XCTAssertEqual(DotCode.layout.stride, 551)
        XCTAssertEqual(bits.count, DotCode.layout.count)
    }

    func testReadsTheReferenceCode() {
        XCTAssertEqual(DotCode.decodeBits(bits), Self.login)
    }

    func testCorrectsMisreadCells() {
        var damaged = bits
        // 25 misread cells touch at most 25 bytes: the 58 error-correction bytes fix up to 29.
        for i in stride(from: 3, to: 888, by: 35) { damaged[i] ^= 1 }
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
