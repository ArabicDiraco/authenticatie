import XCTest
@testable import Authenticatie

/// RFC 6238 (TOTP) and RFC 4226 (HOTP) reference vectors.
final class OTPTests: XCTestCase {
    private let sha1Key = Data("12345678901234567890".utf8)
    private let sha256Key = Data("12345678901234567890123456789012".utf8)
    private let sha512Key = Data("1234567890123456789012345678901234567890123456789012345678901234".utf8)

    func testRFC4226HOTPVectors() {
        let expected = ["755224", "287082", "359152", "969429", "338314",
                        "254676", "287922", "162583", "399871", "520489"]
        for (counter, code) in expected.enumerated() {
            XCTAssertEqual(TOTP.hotp(secret: sha1Key, counter: UInt64(counter), digits: 6, algorithm: .sha1),
                           code, "counter \(counter)")
        }
    }

    func testRFC6238TOTPVectors() {
        let vectors: [(TimeInterval, String, String, String)] = [
            (59, "94287082", "46119246", "90693936"),
            (1_111_111_109, "07081804", "68084774", "25091201"),
            (1_111_111_111, "14050471", "67062674", "99943326"),
            (1_234_567_890, "89005924", "91819424", "93441116"),
            (2_000_000_000, "69279037", "90698825", "38618901"),
            (20_000_000_000, "65353130", "77737706", "47863826"),
        ]
        for (time, sha1, sha256, sha512) in vectors {
            let date = Date(timeIntervalSince1970: time)
            XCTAssertEqual(TOTP.code(secret: sha1Key, date: date, digits: 8, algorithm: .sha1), sha1, "SHA1 @ \(time)")
            XCTAssertEqual(TOTP.code(secret: sha256Key, date: date, digits: 8, algorithm: .sha256), sha256, "SHA256 @ \(time)")
            XCTAssertEqual(TOTP.code(secret: sha512Key, date: date, digits: 8, algorithm: .sha512), sha512, "SHA512 @ \(time)")
        }
    }

    func testSixDigitCodeKeepsLeadingZeros() {
        // 07081804 truncated to 6 digits is 081804.
        let date = Date(timeIntervalSince1970: 1_111_111_109)
        XCTAssertEqual(TOTP.code(secret: sha1Key, date: date, digits: 6), "081804")
    }
}

final class Base32Tests: XCTestCase {
    func testRFC4648Vectors() {
        XCTAssertEqual(Base32.decode("MY======"), Data("f".utf8))
        XCTAssertEqual(Base32.decode("MZXW6YTBOI======"), Data("foobar".utf8))
        XCTAssertEqual(Base32.decode("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"), Data("12345678901234567890".utf8))
    }

    func testIgnoresCaseSpacesAndDashes() {
        XCTAssertEqual(Base32.decode("mzxw 6ytb-oi"), Data("foobar".utf8))
    }

    func testRejectsInvalidInput() {
        XCTAssertNil(Base32.decode(""))
        XCTAssertNil(Base32.decode("MZXW1"))   // 1 is not in the alphabet
        XCTAssertNil(Base32.decode("====="))
    }
}

final class OTPAuthURITests: XCTestCase {
    func testParsesFullURI() throws {
        let uri = "otpauth://totp/Example:alice@example.com?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=Example&algorithm=SHA256&digits=8&period=60"
        let account = try XCTUnwrap(Account(otpauth: uri))
        XCTAssertEqual(account.issuer, "Example")
        XCTAssertEqual(account.name, "alice@example.com")
        XCTAssertEqual(account.secret, Data("12345678901234567890".utf8))
        XCTAssertEqual(account.algorithm, .sha256)
        XCTAssertEqual(account.digits, 8)
        XCTAssertEqual(account.period, 60)
    }

    func testDefaultsAndIssuerFromQuery() throws {
        let account = try XCTUnwrap(Account(otpauth: "otpauth://totp/bob?secret=MZXW6YTBOI&issuer=Acme"))
        XCTAssertEqual(account.issuer, "Acme")
        XCTAssertEqual(account.name, "bob")
        XCTAssertEqual(account.algorithm, .sha1)
        XCTAssertEqual(account.digits, 6)
        XCTAssertEqual(account.period, 30)
    }

    func testOutOfRangeValuesFallBack() throws {
        let account = try XCTUnwrap(Account(otpauth: "otpauth://totp/x?secret=MZXW6YTBOI&digits=12&period=0&algorithm=MD5"))
        XCTAssertEqual(account.digits, 6)
        XCTAssertEqual(account.period, 30)
        XCTAssertEqual(account.algorithm, .sha1)
    }

    func testRejectsInvalidURIs() {
        XCTAssertNil(Account(otpauth: "https://example.com"))
        XCTAssertNil(Account(otpauth: "otpauth://hotp/x?secret=MZXW6YTBOI"))
        XCTAssertNil(Account(otpauth: "otpauth://totp/x"))
        XCTAssertNil(Account(otpauth: "otpauth://totp/x?secret=not-base32!"))
    }
}

final class EmailValidatorTests: XCTestCase {
    func testAcceptsValidAddresses() {
        XCTAssertTrue(EmailValidator.isValid("alice@example.com"))
        XCTAssertTrue(EmailValidator.isValid("first.last+tag@sub.authic.org"))
    }

    func testRejectsInvalidAddresses() {
        for bad in ["", "alice", "alice@", "@example.com", "alice@example", "al ice@example.com", "alice@example.c"] {
            XCTAssertFalse(EmailValidator.isValid(bad), bad)
        }
    }
}

@MainActor
final class AccountSecurityDecodingTests: XCTestCase {
    func testParsesServerDatesWithAnyFractionPrecision() throws {
        let seven = try XCTUnwrap(AccountSecurityAPI.parseDate("2026-12-15T09:12:00.1234567+00:00"))
        let none = try XCTUnwrap(AccountSecurityAPI.parseDate("2026-12-15T09:12:00+00:00"))
        XCTAssertEqual(seven.timeIntervalSince(none), 0.123, accuracy: 0.001)
        XCTAssertNotNil(AccountSecurityAPI.parseDate("2026-12-15T09:12:00.5Z"))
        XCTAssertNil(AccountSecurityAPI.parseDate("15-12-2026"))
    }

    func testDeviceNameFromAppUserAgent() throws {
        let json = """
        [{"id":"5d2ed080-0000-4000-8000-000000000001","createdAt":"2026-12-15T09:12:00+00:00",
          "lastSeenAt":"2026-12-15T10:02:00.123456+00:00","userAgent":"AUTHENTIC/1.0 (iPhone; iOS 17.2)",
          "ip":"203.0.113.20","current":true},
         {"id":"5d2ed080-0000-4000-8000-000000000002","createdAt":"2026-12-15T09:12:00+00:00",
          "lastSeenAt":"2026-12-15T09:12:00+00:00","userAgent":"curl/8.0","ip":null,"current":false}]
        """
        let devices = try AccountSecurityAPI.decoder.decode([DeviceSession].self, from: Data(json.utf8))
        XCTAssertEqual(devices[0].displayName, "iPhone · iOS 17.2")
        XCTAssertEqual(devices[0].systemImage, "iphone")
        XCTAssertEqual(devices[1].displayName, "Unknown device")
        XCTAssertEqual(devices[0].model, "iPhone")
        XCTAssertEqual(devices[0].system, "iOS 17.2")
        XCTAssertEqual(devices[1].model, "Unknown device")
        XCTAssertNil(devices[1].system)
    }

    func testSecurityLogOutcomes() throws {
        let json = """
        [{"id":1,"occurredAt":"2026-12-15T09:12:00+00:00","action":"session.created","ip":"203.0.113.20","currentSession":true},
         {"id":2,"occurredAt":"2026-12-15T09:13:00+00:00","action":"auth.blocked_user_attempt","ip":"198.51.100.7","currentSession":false},
         {"id":3,"occurredAt":"2026-12-15T09:14:00+00:00","action":"session.revoked","ip":null,"currentSession":false}]
        """
        let events = try AccountSecurityAPI.decoder.decode([ActivityEvent].self, from: Data(json.utf8))
        XCTAssertEqual(events[0].outcome.text, "Success")
        XCTAssertEqual(events[0].summary, "Signed in · This device")
        XCTAssertEqual(events[0].category, .signIns)
        XCTAssertEqual(events[1].outcome.text, "Blocked")
        XCTAssertEqual(events[1].origin, "198.51.100.7")
        XCTAssertEqual(events[1].category, .alerts)
        XCTAssertEqual(events[2].outcome.text, "Removed")
        XCTAssertEqual(events[2].origin, "Unknown device")
    }

    func testAutoLockOptions() {
        XCTAssertEqual(AppLock.AutoLock.allCases.map(\.rawValue), [0, 60, 300])
        XCTAssertEqual(AppLock.AutoLock(rawValue: 0), .immediately)
        // An unknown stored value never weakens the lock: the app falls back to "Immediately".
        XCTAssertNil(AppLock.AutoLock(rawValue: 3600))
    }
}
