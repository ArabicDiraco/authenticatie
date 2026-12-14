import Foundation

/// RFC 4648 Base32 decoding, as used for TOTP secrets.
enum Base32 {
    private static let lookup: [Character: UInt32] = {
        var table: [Character: UInt32] = [:]
        for (index, character) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".enumerated() {
            table[character] = UInt32(index)
        }
        return table
    }()

    /// Decodes a Base32 string. Spaces, dashes and padding are ignored; case is ignored.
    static func decode(_ string: String) -> Data? {
        let cleaned = string.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
        guard !cleaned.isEmpty else { return nil }

        var buffer: UInt32 = 0
        var bitCount = 0
        var output = Data()

        for character in cleaned {
            guard let value = lookup[character] else { return nil }
            buffer = (buffer << 5) | value
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                output.append(UInt8((buffer >> UInt32(bitCount)) & 0xff))
            }
        }
        return output
    }
}
