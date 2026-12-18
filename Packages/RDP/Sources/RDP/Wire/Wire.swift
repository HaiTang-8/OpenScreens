import Foundation

/// Reads the fields of a PDU in order, checking that each one is there.
///
/// Offsets count from the start of the bytes it was given, whatever slice of
/// a larger buffer they are.
struct WireReader {
    private let data: Data
    private(set) var offset: Int

    init(_ data: Data) {
        self.data = data
        self.offset = 0
    }

    var count: Int { data.count }
    var remaining: Int { data.count - offset }
    var isAtEnd: Bool { offset >= data.count }

    private func need(_ n: Int, _ what: @autoclosure () -> String) throws {
        guard n >= 0, remaining >= n else {
            throw RDPError.truncated(what())
        }
    }

    mutating func u8(_ what: @autoclosure () -> String = "a byte") throws -> UInt8 {
        try need(1, what())
        defer { offset += 1 }
        return data[data.startIndex + offset]
    }

    mutating func u16le(_ what: @autoclosure () -> String = "a 16-bit field") throws -> UInt16 {
        try need(2, what())
        let base = data.startIndex + offset
        defer { offset += 2 }
        return UInt16(data[base]) | UInt16(data[base + 1]) << 8
    }

    mutating func u16be(_ what: @autoclosure () -> String = "a 16-bit field") throws -> UInt16 {
        try need(2, what())
        let base = data.startIndex + offset
        defer { offset += 2 }
        return UInt16(data[base]) << 8 | UInt16(data[base + 1])
    }

    mutating func u32le(_ what: @autoclosure () -> String = "a 32-bit field") throws -> UInt32 {
        try need(4, what())
        let base = data.startIndex + offset
        defer { offset += 4 }
        return UInt32(data[base]) | UInt32(data[base + 1]) << 8
            | UInt32(data[base + 2]) << 16 | UInt32(data[base + 3]) << 24
    }

    mutating func u32be(_ what: @autoclosure () -> String = "a 32-bit field") throws -> UInt32 {
        try need(4, what())
        let base = data.startIndex + offset
        defer { offset += 4 }
        return UInt32(data[base]) << 24 | UInt32(data[base + 1]) << 16
            | UInt32(data[base + 2]) << 8 | UInt32(data[base + 3])
    }

    mutating func u64le(_ what: @autoclosure () -> String = "a 64-bit field") throws -> UInt64 {
        let low = try u32le(what())
        let high = try u32le(what())
        return UInt64(high) << 32 | UInt64(low)
    }

    mutating func i32le(_ what: @autoclosure () -> String = "a 32-bit field") throws -> Int32 {
        Int32(bitPattern: try u32le(what()))
    }

    mutating func bytes(_ n: Int, _ what: @autoclosure () -> String = "bytes") throws -> Data {
        try need(n, what())
        let base = data.startIndex + offset
        defer { offset += n }
        return data[base..<base + n]
    }

    mutating func skip(_ n: Int, _ what: @autoclosure () -> String = "padding") throws {
        try need(n, what())
        offset += n
    }

    func peekU8() -> UInt8? {
        isAtEnd ? nil : data[data.startIndex + offset]
    }

    /// Whatever is left, from here to the end.
    mutating func rest() -> Data {
        let base = data.startIndex + offset
        offset = data.count
        return data[base..<data.endIndex]
    }

    /// A reader over the next `n` bytes, which this one moves past.
    mutating func sub(_ n: Int, _ what: @autoclosure () -> String = "a nested structure") throws -> WireReader {
        WireReader(Data(try bytes(n, what())))
    }

    /// A UTF-16LE string of `byteCount` bytes, without the terminating null
    /// if there is one.
    mutating func utf16le(byteCount: Int, _ what: @autoclosure () -> String = "a string") throws -> String {
        let raw = try bytes(byteCount, what())
        return String.decodingUTF16LE(raw)
    }
}

/// Builds a PDU field by field.
struct WireWriter {
    private(set) var data: Data

    init(capacity: Int = 64) {
        data = Data()
        data.reserveCapacity(capacity)
    }

    var count: Int { data.count }

    mutating func u8(_ value: UInt8) { data.append(value) }

    mutating func u16le(_ value: UInt16) {
        data.append(UInt8(truncatingIfNeeded: value))
        data.append(UInt8(truncatingIfNeeded: value >> 8))
    }

    mutating func u16be(_ value: UInt16) {
        data.append(UInt8(truncatingIfNeeded: value >> 8))
        data.append(UInt8(truncatingIfNeeded: value))
    }

    mutating func u32le(_ value: UInt32) {
        data.append(UInt8(truncatingIfNeeded: value))
        data.append(UInt8(truncatingIfNeeded: value >> 8))
        data.append(UInt8(truncatingIfNeeded: value >> 16))
        data.append(UInt8(truncatingIfNeeded: value >> 24))
    }

    mutating func u32be(_ value: UInt32) {
        data.append(UInt8(truncatingIfNeeded: value >> 24))
        data.append(UInt8(truncatingIfNeeded: value >> 16))
        data.append(UInt8(truncatingIfNeeded: value >> 8))
        data.append(UInt8(truncatingIfNeeded: value))
    }

    mutating func u64le(_ value: UInt64) {
        u32le(UInt32(truncatingIfNeeded: value))
        u32le(UInt32(truncatingIfNeeded: value >> 32))
    }

    mutating func i32le(_ value: Int32) { u32le(UInt32(bitPattern: value)) }

    mutating func bytes<S: Sequence>(_ bytes: S) where S.Element == UInt8 {
        data.append(contentsOf: bytes)
    }

    mutating func zeros(_ n: Int) {
        data.append(contentsOf: repeatElement(0, count: n))
    }

    /// Text as UTF-16LE, cut or padded with nulls to exactly `byteCount`
    /// bytes, as fixed-size fields want it. The last two bytes stay null.
    mutating func fixedUTF16LE(_ text: String, byteCount: Int) {
        var encoded = text.utf16LEBytes
        let limit = max(0, byteCount - 2)
        if encoded.count > limit {
            encoded = Array(encoded.prefix(limit & ~1))
        }
        data.append(contentsOf: encoded)
        zeros(byteCount - encoded.count)
    }

    /// Overwrites a 16-bit little-endian field written earlier.
    mutating func patchU16le(at offset: Int, _ value: UInt16) {
        data[data.startIndex + offset] = UInt8(truncatingIfNeeded: value)
        data[data.startIndex + offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
    }

    mutating func patchU16be(at offset: Int, _ value: UInt16) {
        data[data.startIndex + offset] = UInt8(truncatingIfNeeded: value >> 8)
        data[data.startIndex + offset + 1] = UInt8(truncatingIfNeeded: value)
    }

    mutating func patchU32le(at offset: Int, _ value: UInt32) {
        for i in 0..<4 {
            data[data.startIndex + offset + i] = UInt8(truncatingIfNeeded: value >> (8 * i))
        }
    }
}

extension String {
    /// The string in UTF-16, little-endian, with no terminator.
    var utf16LEBytes: [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(utf16.count * 2)
        for unit in utf16 {
            bytes.append(UInt8(truncatingIfNeeded: unit))
            bytes.append(UInt8(truncatingIfNeeded: unit >> 8))
        }
        return bytes
    }

    /// The string in UTF-16LE followed by a null character.
    var utf16LEBytesWithNull: [UInt8] {
        utf16LEBytes + [0, 0]
    }

    /// Decodes UTF-16LE, stopping at the first null character.
    static func decodingUTF16LE(_ bytes: Data) -> String {
        var units: [UInt16] = []
        units.reserveCapacity(bytes.count / 2)
        var index = bytes.startIndex
        while index + 1 < bytes.endIndex {
            let unit = UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8
            if unit == 0 { break }
            units.append(unit)
            index += 2
        }
        return String(decoding: units, as: UTF16.self)
    }
}

extension Data {
    /// Lower-case hexadecimal, for logs and tests.
    var hex: String {
        map { String(format: "%02x", $0) }.joined()
    }

    /// Bytes from a hexadecimal string, ignoring spaces.
    init?(hex: String) {
        let digits = hex.filter { !$0.isWhitespace }
        guard digits.count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(digits.count / 2)
        var index = digits.startIndex
        while index < digits.endIndex {
            let next = digits.index(index, offsetBy: 2)
            guard let byte = UInt8(digits[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}
