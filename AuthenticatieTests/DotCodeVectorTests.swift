import Foundation
import XCTest
@testable import Authenticatie

/// The Swift reader against codes made by DIRACO's encoder (sdk/dotcode/authentic-dotcode.js, the
/// same file as ArabicDiraco.auth's packages/authentic-login-server/authentic-dotcode.js).
/// Vectors in DotCodeVectors/, written by sdk/dotcode/tools/swift-vectors.mjs; the JS tests fail if
/// they no longer match the encoder.
final class DotCodeVectorTests: XCTestCase {
    struct Vectors: Decodable {
        struct Bits: Decodable { let id, token, code, bits, damaged: String }
        struct Photo: Decodable { let file, name, id, token, code: String }
        struct Beyond: Decodable { let bits: String }
        let encoderSha256: String
        let bits: [Bits]
        let beyondMargin: Beyond
        let photos: [Photo]
    }

    /// The test bundle's copy (Xcode), else the folder next to this file (command-line runs).
    static func vectorFile(_ name: String) throws -> Data {
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        if let url = Bundle(for: DotCodeVectorTests.self).url(forResource: base, withExtension: ext) {
            return try Data(contentsOf: url)
        }
        let local = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("DotCodeVectors").appendingPathComponent(name)
        return try Data(contentsOf: local)
    }

    private func vectors() throws -> Vectors {
        try JSONDecoder().decode(Vectors.self, from: Self.vectorFile("vectors.json"))
    }

    private func cells(_ text: String) -> [UInt8] { text.map { $0 == "1" ? 1 : 0 } }

    func testReadsEveryEncodedCode() throws {
        let v = try vectors()
        XCTAssertEqual(v.bits.count, 12)
        for item in v.bits {
            XCTAssertEqual(DotCode.decodeBits(cells(item.bits)), DotCode.Login(id: item.id, token: item.token, code: item.code))
        }
    }

    func testCorrectsDamageWithinTheReedSolomonMargin() throws {
        for item in try vectors().bits {
            let clean = cells(item.bits), damaged = cells(item.damaged)
            XCTAssertEqual(zip(clean, damaged).filter { $0 != $1 }.count, 31)
            XCTAssertEqual(DotCode.decodeBits(damaged), DotCode.Login(id: item.id, token: item.token, code: item.code))
        }
    }

    func testRefusesDamageBeyondTheMargin() throws {
        XCTAssertNil(DotCode.decodeBits(cells(try vectors().beyondMargin.bits)))
    }

    /// Camera-like pictures: straight, rotated, upside down, tilted, dim, with glare and a smudge.
    func testReadsCameraLikePhotos() throws {
        let photos = try vectors().photos
        XCTAssertEqual(photos.count, 6)
        for photo in photos {
            let data = try Self.vectorFile(photo.file)
            let width = data.prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            let height = data.dropFirst(4).prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            let gray = [UInt8](data.dropFirst(8))
            XCTAssertEqual(gray.count, width * height)
            let read = DotCode.read(gray: gray, width: width, height: height)
            XCTAssertEqual(read, DotCode.Login(id: photo.id, token: photo.token, code: photo.code), photo.name)
        }
    }

    /// What the scanner hands on is the same link DIRACO's QR code carries, so both lead to one flow.
    func testDotCodeBecomesAnOfficialLoginLink() throws {
        let item = try XCTUnwrap(try vectors().bits.first)
        let login = try XCTUnwrap(DotCode.decodeBits(cells(item.bits)))
        let text = login.appLink { LoginLink.hash(id: $0, token: $1, code: $2) }
        let link = try XCTUnwrap(LoginLink(string: text))
        XCTAssertEqual(link.id, item.id)
        XCTAssertEqual(link.token, item.token)
        XCTAssertEqual(link.code, item.code)
        XCTAssertEqual(LoginLink(string: "https://\(LoginLink.webHost)/\(link.hash)/\(link.id)/\(link.token)/\(link.code)"), link)
    }
}
