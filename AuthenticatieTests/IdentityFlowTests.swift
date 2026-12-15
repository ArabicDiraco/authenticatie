import XCTest
@testable import Authenticatie

/// Synthetic documents for "Utopia" (UTO, the ICAO fictitious state). No real person.
enum SyntheticMRZ {
    static let passport = """
    P<UTOSPECIMEN<<TEST<PERSON<<<<<<<<<<<<<<<<<<
    X123456785UTO9001158F3412318<<<<<<<<<<<<<<08
    """
    static let idCard = """
    I<UTOD987654327<<<<<<<<<<<<<<<
    9001158M3412318UTO<<<<<<<<<<<4
    SPECIMEN<<TEST<PERSON<<<<<<<<<
    """
}

final class MRZScanAssemblerTests: XCTestCase {
    private func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }

    func testFindsPassportAmongOtherTextInAnyOrder() throws {
        let p = lines(SyntheticMRZ.passport)
        let ocr = ["PASSPORT", "UTOPIA", p[1], "Surname / Nom", p[0], "Date of expiry 31 DEC 2034"]
        let result = try XCTUnwrap(MRZScanAssembler.match(ocr, expecting: .td3))
        XCTAssertEqual(result.documentNumber, "X12345678")
        XCTAssertEqual(result.surname, "SPECIMEN")
        XCTAssertEqual(result.givenNames, "TEST PERSON")
    }

    func testFindsIDCardWithOCRSpacesAndGuillemets() throws {
        var c = lines(SyntheticMRZ.idCard)
        c[2] = "SPECIMEN«TEST<PERSON<<<<<<<<<" // OCR often reads "<<" as "«"
        c[1] = "9001158M3412318UTO <<<<<<<<<<<4"
        let result = try XCTUnwrap(MRZScanAssembler.match(c.reversed(), expecting: .td1))
        XCTAssertEqual(result.documentNumber, "D98765432")
        XCTAssertEqual(result.surname, "SPECIMEN")
    }

    func testIgnoresAMisreadFrame() {
        var p = lines(SyntheticMRZ.passport)
        p[1] = p[1].replacingOccurrences(of: "X12345678", with: "X12345B78")
        XCTAssertNil(MRZScanAssembler.match(p, expecting: .td3))
    }

    func testRespectsExpectedFormat() {
        XCTAssertNil(MRZScanAssembler.match(lines(SyntheticMRZ.passport), expecting: .td1))
        XCTAssertNotNil(MRZScanAssembler.match(lines(SyntheticMRZ.passport), expecting: nil))
    }

    func testSyntheticDocumentsAreValidAndNotExpired() throws {
        for text in [SyntheticMRZ.passport, SyntheticMRZ.idCard] {
            let mrz = try XCTUnwrap(MRZParser.parse(text))
            XCTAssertTrue(mrz.allCheckDigitsValid, "\(mrz.checks)")
            XCTAssertGreaterThan(try XCTUnwrap(mrz.expiry), Date(timeIntervalSince1970: 1_798_000_000)) // after 2026
        }
    }

    func testBirthDateCentury() throws {
        let mrz = try XCTUnwrap(MRZParser.parse(SyntheticMRZ.passport))
        let now = Date(timeIntervalSince1970: 1_797_292_800) // 2026-12-15
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(utc.component(.year, from: try XCTUnwrap(mrz.birth(relativeTo: now))), 1990)
    }
}

final class DocumentKindTests: XCTestCase {
    func testDocumentCodesMatchTheChosenKind() {
        XCTAssertTrue(DocumentKind.passport.matches(documentCode: "P"))
        XCTAssertFalse(DocumentKind.passport.matches(documentCode: "I"))
        XCTAssertTrue(DocumentKind.europeanId.matches(documentCode: "ID"))
        XCTAssertTrue(DocumentKind.uaeEmiratesId.matches(documentCode: "IL"))
        XCTAssertTrue(DocumentKind.residencePermit.matches(documentCode: "AR"))
        XCTAssertFalse(DocumentKind.europeanId.matches(documentCode: "P"))
        XCTAssertFalse(DocumentKind.drivingLicence.canBeScanned)
    }

    func testRawValuesMatchTheAPI() {
        XCTAssertEqual(DocumentKind.allCases.map(\.rawValue),
                       ["passport", "uae_emirates_id", "european_id", "driving_licence", "residence_permit"])
    }
}

@MainActor
final class IdentityVerificationModelTests: XCTestCase {
    private func decode(status: String, results: [String]) throws -> IdentityVerification {
        let names = ["document_authenticity", "data_consistency", "liveness", "face_match"]
        let checks = zip(names, results).map { #"{"name":"\#($0)","result":"\#($1)"}"# }.joined(separator: ",")
        let json = """
        {"id":"5d2ed080-0000-4000-8000-000000000003","documentType":"passport","status":"\(status)",
         "createdAt":"2026-12-15T09:12:00.123456+00:00","updatedAt":"2026-12-15T09:12:00+00:00","decidedAt":null,
         "checks":[\(checks)]}
        """
        return try AccountSecurityAPI.decoder.decode(IdentityVerification.self, from: Data(json.utf8))
    }

    func testVerifiedRequiresServerStatusAndAllChecksPassed() throws {
        let all = Array(repeating: "passed", count: 4)
        XCTAssertTrue(try decode(status: "verified", results: all).isVerified)
        // A status alone is not enough, and passed checks alone are not enough.
        XCTAssertFalse(try decode(status: "verified", results: ["passed", "passed", "pending", "passed"]).isVerified)
        XCTAssertFalse(try decode(status: "manual_review", results: all).isVerified)
        XCTAssertFalse(try decode(status: "pending", results: ["pending", "pending", "pending", "pending"]).isVerified)
    }

    func testOpenAndRejected() throws {
        XCTAssertTrue(try decode(status: "pending", results: []).isOpen)
        XCTAssertTrue(try decode(status: "rejected", results: []).isRejected)
        XCTAssertFalse(try decode(status: "verified", results: []).isVerified) // no checks → never verified
        XCTAssertEqual(try decode(status: "pending", results: []).document, .passport)
    }
}
