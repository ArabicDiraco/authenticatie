import Foundation

/// Turns live OCR text (one transcript per recognised block, in any order) into an MRZ.
///
/// Only a result whose check digits are all valid is returned, so a partial or misread frame is
/// ignored and the camera keeps looking. A match is still just a reading: it verifies nothing.
enum MRZScanAssembler {
    /// Bounds the work per frame: at most this many candidate lines are combined.
    static let maxCandidates = 8

    static func match(_ transcripts: [String], expecting format: MRZResult.Format? = nil) -> MRZResult? {
        let lines = candidates(from: transcripts)
        if format != .td1 {
            let td3 = Array(lines.filter { $0.count == 44 }.prefix(maxCandidates))
            for first in td3 where first.hasPrefix("P") {
                for second in td3 where second != first {
                    if let result = valid("\(first)\n\(second)") { return result }
                }
            }
        }
        if format != .td3 {
            let td1 = Array(lines.filter { $0.count == 30 }.prefix(maxCandidates))
            for first in td1 {
                for second in td1 where second != first {
                    for third in td1 where third != first && third != second {
                        if let result = valid("\(first)\n\(second)\n\(third)") { return result }
                    }
                }
            }
        }
        return nil
    }

    private static func isMRZCharacter(_ c: Character) -> Bool {
        if c == "<" { return true }
        guard let ascii = c.asciiValue else { return false }
        return (ascii >= 65 && ascii <= 90) || (ascii >= 48 && ascii <= 57) // A–Z, 0–9
    }

    /// Normalised lines that could be MRZ lines: upper-case, no spaces, only A–Z, 0–9 and "<",
    /// exactly 30 or 44 characters. "«" (a common OCR reading of "<<") is expanded.
    static func candidates(from transcripts: [String]) -> [String] {
        var seen = Set<String>()
        let lines: [Substring] = transcripts.flatMap { $0.split(whereSeparator: \.isNewline) }
        let normalised: [String] = lines.map { (line: Substring) -> String in
            String(line).uppercased()
                .replacingOccurrences(of: "«", with: "<<")
                .filter { (c: Character) -> Bool in !c.isWhitespace }
        }
        return normalised
            .filter { (line: String) -> Bool in
                guard line.count == 30 || line.count == 44, line.contains("<") else { return false }
                return line.allSatisfy(isMRZCharacter)
            }
            .filter { (line: String) -> Bool in seen.insert(line).inserted }
    }

    private static func valid(_ text: String) -> MRZResult? {
        guard let result = MRZParser.parse(text), result.allCheckDigitsValid else { return nil }
        return result
    }
}
