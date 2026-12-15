import XCTest
@testable import Authenticatie

/// Uses the fictitious "Utopia" specimen documents from ICAO Doc 9303 (synthetic data, no real person).
final class MRZParserTests: XCTestCase {
    private let passport = """
    P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<
    L898902C36UTO7408122F1204159ZE184226B<<<<<10
    """

    private let idCard = """
    I<UTOD231458907<<<<<<<<<<<<<<<
    7408122F1204159UTO<<<<<<<<<<<6
    ERIKSSON<<ANNA<MARIA<<<<<<<<<<
    """

    func testCheckDigitExamplesFromDoc9303() {
        XCTAssertEqual(MRZParser.checkDigit("L898902C3"), 6)
        XCTAssertEqual(MRZParser.checkDigit("740812"), 2)
        XCTAssertEqual(MRZParser.checkDigit("120415"), 9)
        XCTAssertEqual(MRZParser.checkDigit("<<<<<"), 0)
    }

    func testParsesPassportTD3() throws {
        let mrz = try XCTUnwrap(MRZParser.parse(passport))
        XCTAssertEqual(mrz.format, .td3)
        XCTAssertEqual(mrz.documentCode, "P")
        XCTAssertEqual(mrz.issuingState, "UTO")
        XCTAssertEqual(mrz.documentNumber, "L898902C3")
        XCTAssertEqual(mrz.surname, "ERIKSSON")
        XCTAssertEqual(mrz.givenNames, "ANNA MARIA")
        XCTAssertEqual(mrz.nationality, "UTO")
        XCTAssertEqual(mrz.birthDate, "740812")
        XCTAssertEqual(mrz.sex, "F")
        XCTAssertEqual(mrz.expiryDate, "120415")
        XCTAssertEqual(mrz.optionalData, "ZE184226B")
        XCTAssertTrue(mrz.allCheckDigitsValid, "\(mrz.checks)")
    }

    func testParsesIdentityCardTD1() throws {
        let mrz = try XCTUnwrap(MRZParser.parse(idCard))
        XCTAssertEqual(mrz.format, .td1)
        XCTAssertEqual(mrz.documentCode, "I")
        XCTAssertEqual(mrz.documentNumber, "D23145890")
        XCTAssertEqual(mrz.surname, "ERIKSSON")
        XCTAssertEqual(mrz.givenNames, "ANNA MARIA")
        XCTAssertEqual(mrz.birthDate, "740812")
        XCTAssertEqual(mrz.expiryDate, "120415")
        XCTAssertTrue(mrz.allCheckDigitsValid, "\(mrz.checks)")
    }

    func testDetectsASingleMisreadCharacter() throws {
        // OCR read the "8" of the document number as "B".
        let misread = passport.replacingOccurrences(of: "L898902C36", with: "LB98902C36")
        let mrz = try XCTUnwrap(MRZParser.parse(misread))
        XCTAssertFalse(mrz.allCheckDigitsValid)
        XCTAssertEqual(mrz.checks.filter { !$0.isValid }.map(\.field), ["document number", "composite"])
    }

    func testToleratesSpacesAndLowercaseFromOCR() throws {
        let noisy = passport.lowercased().replacingOccurrences(of: "<<anna", with: "<< anna")
        XCTAssertTrue(try XCTUnwrap(MRZParser.parse(noisy)).allCheckDigitsValid)
    }

    func testRejectsWrongShapes() {
        XCTAssertNil(MRZParser.parse(""))
        XCTAssertNil(MRZParser.parse("P<UTOERIKSSON<<ANNA"))
        XCTAssertNil(MRZParser.parse(passport + "\nEXTRA"))
        XCTAssertNil(MRZParser.parse(passport.replacingOccurrences(of: "P<UTO", with: "P-UTO")))
    }

    func testExpiryDate() throws {
        let expiry = try XCTUnwrap(MRZParser.parse(passport)?.expiry)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(calendar.dateComponents([.year, .month, .day], from: expiry),
                       DateComponents(year: 2012, month: 4, day: 15))
        XCTAssertNil(MRZParser.date(fromYYMMDD: "991340", century: 2000))
    }
}
