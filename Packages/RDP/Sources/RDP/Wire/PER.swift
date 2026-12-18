import Foundation

/// The aligned Packed Encoding Rules, as far as T.124 (GCC) and T.125 (MCS)
/// use them in an RDP connection: choices, lengths, small integers, and a
/// few strings, each written the one way RDP writes it.
enum PER {

    /// ITU-T T.124 (02/98), the identifier GCC's connect data starts with.
    static let t124Identifier: [UInt8] = [0x00, 0x14, 0x7C, 0x00, 0x01]

    // MARK: Writing

    static func length(_ value: Int) -> [UInt8] {
        if value < 0x80 { return [UInt8(value)] }
        return [0x80 | UInt8((value >> 8) & 0x7F), UInt8(value & 0xFF)]
    }

    static func objectIdentifier(_ oid: [UInt8]) -> [UInt8] {
        [UInt8(oid.count)] + oid
    }

    /// A string of digits, packed two to a byte, of at least `minimum` digits.
    static func numericString(_ digits: String, minimum: Int) -> [UInt8] {
        let values = digits.compactMap { $0.wholeNumberValue }.map(UInt8.init)
        var result = length(values.count - minimum)
        var index = 0
        while index < values.count {
            let high = values[index]
            let low = index + 1 < values.count ? values[index + 1] : 0
            result.append(high << 4 | low)
            index += 2
        }
        return result
    }

    static func octetString(_ bytes: [UInt8], minimum: Int) -> [UInt8] {
        length(bytes.count - minimum) + bytes
    }

    /// An integer constrained to start at `minimum`, as two bytes.
    static func integer16(_ value: Int, minimum: Int) -> [UInt8] {
        let offset = UInt16(clamping: value - minimum)
        return [UInt8(offset >> 8), UInt8(offset & 0xFF)]
    }

    // MARK: Reading

    struct Reader {
        var wire: WireReader

        init(_ data: Data) { wire = WireReader(data) }

        mutating func choice() throws -> UInt8 { try wire.u8("a PER choice") }

        mutating func length() throws -> Int {
            let first = try wire.u8("a PER length")
            if first & 0x80 == 0 { return Int(first) }
            let second = try wire.u8("a PER length")
            return Int(first & 0x7F) << 8 | Int(second)
        }

        mutating func objectIdentifier(expecting oid: [UInt8]) throws {
            let count = Int(try wire.u8("an object identifier"))
            let bytes = try wire.bytes(count, "an object identifier")
            guard Array(bytes) == oid else {
                throw RDPError.malformed("GCC data carries an unexpected object identifier")
            }
        }

        mutating func integer16(minimum: Int) throws -> Int {
            Int(try wire.u16be("a PER integer")) + minimum
        }

        mutating func integer() throws -> Int {
            let count = try length()
            guard count >= 1, count <= 4 else {
                throw RDPError.malformed("a PER integer of \(count) bytes")
            }
            var value = 0
            for _ in 0..<count { value = value << 8 | Int(try wire.u8("a PER integer")) }
            return value
        }

        mutating func enumerated() throws -> Int { Int(try wire.u8("a PER enumeration")) }

        mutating func numberOfSets() throws -> Int { Int(try wire.u8("a PER set count")) }

        mutating func octetString(minimum: Int) throws -> Data {
            let count = try length() + minimum
            return try wire.bytes(count, "a PER octet string")
        }

        mutating func rest() -> Data { wire.rest() }
    }
}
