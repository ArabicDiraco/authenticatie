import Foundation

/// Machine-readable zone of a passport (TD3, 2 × 44) or ID card (TD1, 3 × 30), ICAO Doc 9303.
///
/// Valid check digits only mean the MRZ was read consistently. They say nothing about whether the
/// document is genuine or belongs to the person holding it: that needs the chip (NFC, passive
/// authentication) and a server-side review. A parsed MRZ never marks anyone as verified.
struct MRZResult: Hashable {
    enum Format: Hashable { case td1, td3 }

    struct Check: Hashable {
        let field: String
        let isValid: Bool
    }

    let format: Format
    /// "P" passport, "I"/"ID"/"A"/"C" identity and similar documents.
    let documentCode: String
    let issuingState: String
    let documentNumber: String
    let surname: String
    let givenNames: String
    let nationality: String
    /// YYMMDD as printed.
    let birthDate: String
    /// "M", "F" or "<" (unspecified).
    let sex: String
    /// YYMMDD as printed.
    let expiryDate: String
    let optionalData: String
    let checks: [Check]

    var allCheckDigitsValid: Bool { checks.allSatisfy(\.isValid) }

    /// The expiry date (always 20YY), for showing "expired" before the user goes further.
    var expiry: Date? { MRZParser.date(fromYYMMDD: expiryDate, century: 2000) }

    /// Date of birth. A two-digit year later than this year's is taken as 19YY.
    func birth(relativeTo now: Date = .now) -> Date? {
        guard let yy = Int(birthDate.prefix(2)) else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let currentYY = utc.component(.year, from: now) % 100
        return MRZParser.date(fromYYMMDD: birthDate, century: yy > currentYY ? 1900 : 2000)
    }
}

enum MRZParser {
    /// Parses MRZ text, e.g. from Vision OCR. Spaces are removed and letters upper-cased;
    /// returns nil when the lines don't have a TD1 or TD3 shape.
    static func parse(_ text: String) -> MRZResult? {
        let lines = text.uppercased()
            .split(whereSeparator: \.isNewline)
            .map { $0.filter { !$0.isWhitespace } }
            .filter { !$0.isEmpty }
        if lines.count == 2, lines.allSatisfy({ $0.count == 44 && isMRZ($0) }) {
            return parseTD3(Array(lines[0]), Array(lines[1]))
        }
        if lines.count == 3, lines.allSatisfy({ $0.count == 30 && isMRZ($0) }) {
            return parseTD1(Array(lines[0]), Array(lines[1]), Array(lines[2]))
        }
        return nil
    }

    /// ICAO 9303 check digit: weights 7, 3, 1; digits as-is, A–Z = 10–35, "<" = 0.
    static func checkDigit(_ value: some StringProtocol) -> Int {
        let weights = [7, 3, 1]
        var total = 0
        for (index, character) in value.enumerated() {
            total += characterValue(character) * weights[index % 3]
        }
        return total % 10
    }

    static func date(fromYYMMDD value: String, century: Int) -> Date? {
        guard value.count == 6, let number = Int(value) else { return nil }
        var components = DateComponents()
        components.year = century + number / 10000
        components.month = (number / 100) % 100
        components.day = number % 100
        components.timeZone = TimeZone(identifier: "UTC")
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: components),
              calendar.component(.month, from: date) == components.month else { return nil }
        return date
    }

    // MARK: - Private

    private static func isMRZ(_ line: String) -> Bool {
        line.allSatisfy { $0 == "<" || ("A"..."Z").contains($0) || ("0"..."9").contains($0) }
    }

    private static func characterValue(_ character: Character) -> Int {
        if let digit = character.wholeNumberValue { return digit }
        if let ascii = character.asciiValue, (65...90).contains(ascii) { return Int(ascii) - 55 }
        return 0
    }

    private static func field(_ line: [Character], _ range: Range<Int>) -> String {
        String(line[range])
    }

    private static func clean(_ value: String) -> String {
        value.replacingOccurrences(of: "<", with: " ").trimmingCharacters(in: .whitespaces)
    }

    private static func check(_ name: String, _ value: String, _ digit: Character) -> MRZResult.Check {
        let expected = digit == "<" ? 0 : digit.wholeNumberValue
        return .init(field: name, isValid: expected == checkDigit(value))
    }

    private static func names(_ raw: String) -> (surname: String, given: String) {
        let parts = raw.components(separatedBy: "<<")
        let surname = clean(parts.first ?? "")
        let given = parts.dropFirst().map(clean).filter { !$0.isEmpty }.joined(separator: " ")
        return (surname, given)
    }

    private static func parseTD3(_ l1: [Character], _ l2: [Character]) -> MRZResult {
        let (surname, given) = names(field(l1, 5..<44))
        let composite = field(l2, 0..<10) + field(l2, 13..<20) + field(l2, 21..<43)
        return MRZResult(
            format: .td3,
            documentCode: clean(field(l1, 0..<2)),
            issuingState: clean(field(l1, 2..<5)),
            documentNumber: clean(field(l2, 0..<9)),
            surname: surname,
            givenNames: given,
            nationality: clean(field(l2, 10..<13)),
            birthDate: field(l2, 13..<19),
            sex: field(l2, 20..<21),
            expiryDate: field(l2, 21..<27),
            optionalData: clean(field(l2, 28..<42)),
            checks: [
                check("document number", field(l2, 0..<9), l2[9]),
                check("date of birth", field(l2, 13..<19), l2[19]),
                check("expiry date", field(l2, 21..<27), l2[27]),
                check("optional data", field(l2, 28..<42), l2[42]),
                check("composite", composite, l2[43]),
            ])
    }

    private static func parseTD1(_ l1: [Character], _ l2: [Character], _ l3: [Character]) -> MRZResult {
        let (surname, given) = names(field(l3, 0..<30))
        let composite = field(l1, 5..<30) + field(l2, 0..<7) + field(l2, 8..<15) + field(l2, 18..<29)
        return MRZResult(
            format: .td1,
            documentCode: clean(field(l1, 0..<2)),
            issuingState: clean(field(l1, 2..<5)),
            documentNumber: clean(field(l1, 5..<14)),
            surname: surname,
            givenNames: given,
            nationality: clean(field(l2, 15..<18)),
            birthDate: field(l2, 0..<6),
            sex: field(l2, 7..<8),
            expiryDate: field(l2, 8..<14),
            optionalData: clean(field(l1, 15..<30) + field(l2, 18..<29)),
            checks: [
                check("document number", field(l1, 5..<14), l1[14]),
                check("date of birth", field(l2, 0..<6), l2[6]),
                check("expiry date", field(l2, 8..<14), l2[14]),
                check("composite", composite, l2[29]),
            ])
    }
}
