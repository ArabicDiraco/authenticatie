import XCTest
@testable import Authenticatie

/// Profile, export, deletion and approval keys: parsing and error mapping of the server's answers.
final class UserDataTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try AccountSecurityAPI.decoder.decode(type, from: Data(json.utf8))
    }

    private func error(_ status: Int, _ json: String) -> UserDataError? {
        UserDataError.forResponse(status: status, data: Data(json.utf8)) as? UserDataError
    }

    func testSavingKeepsLanguageAndTimeZone() throws {
        var profile = try decode(UserProfileDetails.self, """
        {"firstName":"Sam","middleName":null,"lastName":"Vos","dateOfBirth":"1990-03-31","preferredLanguage":"nl","timeZone":"Europe/Amsterdam","updatedAt":"2026-12-29T08:00:00.1234567Z"}
        """)
        profile.lastName = "Bos"
        let sent = try JSONDecoder().decode(UserProfileDetails.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(sent.lastName, "Bos")
        XCTAssertEqual(sent.preferredLanguage, "nl")
        XCTAssertEqual(sent.timeZone, "Europe/Amsterdam")
        XCTAssertEqual(sent.dateOfBirth, "1990-03-31")
    }

    func testBirthdayKeepsItsCalendarDay() {
        var profile = UserProfileDetails(dateOfBirth: "2000-02-29")
        let day = profile.birthday
        XCTAssertNotNil(day)
        profile.birthday = day
        XCTAssertEqual(profile.dateOfBirth, "2000-02-29")
        profile.birthday = nil
        XCTAssertNil(profile.dateOfBirth)
    }

    func testDeletionAndApprovalKeyParse() throws {
        let deletion = try decode(AccountDeletionRequest.self, """
        {"id":"3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d","status":"pending","requestedAt":"2026-12-29T08:00:00Z","scheduledFor":"2027-01-28T08:00:00.1234567+00:00","cancelledAt":null}
        """)
        XCTAssertTrue(deletion.isPending)
        let key = try decode(ApprovalKey.self, """
        {"id":"3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d","name":"iPhone","createdAt":"2026-12-29T08:00:00Z","lastUsedAt":null,"paymentsAllowedFrom":"2026-12-30T08:00:00Z","thisSession":true}
        """)
        XCTAssertTrue(key.thisSession)
        XCTAssertNil(key.lastUsedAt)
    }

    func testRecoveryCodesStatusParses() throws {
        XCTAssertNil(try decode(RecoveryCodesStatus.self, #"{"remaining":0,"createdAt":null}"#).createdAt)
        XCTAssertEqual(try decode(RecoveryCodesStatus.self, #"{"remaining":9,"createdAt":"2026-12-29T08:00:00.1234567Z"}"#).remaining, 9)
    }

    func testServerAnswersMapToClearErrors() {
        XCTAssertEqual(error(403, #"{"code":"step_up_required"}"#), .signInAgain)
        XCTAssertEqual(error(409, #"{"code":"deletion_already_requested"}"#), .alreadyScheduled)
        XCTAssertEqual(error(409, #"{"code":"last_passkey"}"#), .lastPasskey)
        XCTAssertEqual(error(404, ""), .notOnServer)
        XCTAssertEqual(error(400, #"{"code":"invalid_profile","errors":{"firstName":["At most 100 characters."]}}"#),
                       .invalidProfile("At most 100 characters."))
        XCTAssertNil(error(500, ""))
    }
}
