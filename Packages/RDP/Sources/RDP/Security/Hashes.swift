import Crypto
import Foundation

/// MD4 (RFC 1320). NTLM keys a password with it: the "NT hash" is the MD4 of
/// the password in UTF-16LE. Nothing else here uses it, and nothing should.
enum MD4 {
    static func hash<D: DataProtocol>(_ message: D) -> [UInt8] {
        var bytes = Array(message)
        let bitLength = UInt64(bytes.count) &* 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for i in 0..<8 { bytes.append(UInt8(truncatingIfNeeded: bitLength >> (8 * UInt64(i)))) }

        var a: UInt32 = 0x6745_2301
        var b: UInt32 = 0xEFCD_AB89
        var c: UInt32 = 0x98BA_DCFE
        var d: UInt32 = 0x1032_5476

        @inline(__always) func rotl(_ x: UInt32, _ s: UInt32) -> UInt32 { x << s | x >> (32 - s) }
        @inline(__always) func f(_ x: UInt32, _ y: UInt32, _ z: UInt32) -> UInt32 { (x & y) | (~x & z) }
        @inline(__always) func g(_ x: UInt32, _ y: UInt32, _ z: UInt32) -> UInt32 { (x & y) | (x & z) | (y & z) }
        @inline(__always) func h(_ x: UInt32, _ y: UInt32, _ z: UInt32) -> UInt32 { x ^ y ^ z }

        var x = [UInt32](repeating: 0, count: 16)
        var block = 0
        while block < bytes.count {
            for i in 0..<16 {
                let o = block + i * 4
                x[i] = UInt32(bytes[o]) | UInt32(bytes[o + 1]) << 8
                    | UInt32(bytes[o + 2]) << 16 | UInt32(bytes[o + 3]) << 24
            }
            let (aa, bb, cc, dd) = (a, b, c, d)

            let shifts1: [UInt32] = [3, 7, 11, 19]
            for i in 0..<16 {
                let s = shifts1[i % 4]
                switch i % 4 {
                case 0: a = rotl(a &+ f(b, c, d) &+ x[i], s)
                case 1: d = rotl(d &+ f(a, b, c) &+ x[i], s)
                case 2: c = rotl(c &+ f(d, a, b) &+ x[i], s)
                default: b = rotl(b &+ f(c, d, a) &+ x[i], s)
                }
            }

            let order2 = [0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15]
            let shifts2: [UInt32] = [3, 5, 9, 13]
            for i in 0..<16 {
                let k = order2[i]
                let s = shifts2[i % 4]
                switch i % 4 {
                case 0: a = rotl(a &+ g(b, c, d) &+ x[k] &+ 0x5A82_7999, s)
                case 1: d = rotl(d &+ g(a, b, c) &+ x[k] &+ 0x5A82_7999, s)
                case 2: c = rotl(c &+ g(d, a, b) &+ x[k] &+ 0x5A82_7999, s)
                default: b = rotl(b &+ g(c, d, a) &+ x[k] &+ 0x5A82_7999, s)
                }
            }

            let order3 = [0, 8, 4, 12, 2, 10, 6, 14, 1, 9, 5, 13, 3, 11, 7, 15]
            let shifts3: [UInt32] = [3, 9, 11, 15]
            for i in 0..<16 {
                let k = order3[i]
                let s = shifts3[i % 4]
                switch i % 4 {
                case 0: a = rotl(a &+ h(b, c, d) &+ x[k] &+ 0x6ED9_EBA1, s)
                case 1: d = rotl(d &+ h(a, b, c) &+ x[k] &+ 0x6ED9_EBA1, s)
                case 2: c = rotl(c &+ h(d, a, b) &+ x[k] &+ 0x6ED9_EBA1, s)
                default: b = rotl(b &+ h(c, d, a) &+ x[k] &+ 0x6ED9_EBA1, s)
                }
            }

            a = a &+ aa
            b = b &+ bb
            c = c &+ cc
            d = d &+ dd
            block += 64
        }

        var digest: [UInt8] = []
        for word in [a, b, c, d] {
            for i in 0..<4 { digest.append(UInt8(truncatingIfNeeded: word >> (8 * UInt32(i)))) }
        }
        return digest
    }
}

/// RC4, which NTLM seals messages with. One instance is one keystream, and
/// NTLM keeps it running from one message to the next.
struct RC4 {
    private var state: [UInt8]
    private var i: UInt8 = 0
    private var j: UInt8 = 0

    init<K: Collection>(key: K) where K.Element == UInt8 {
        let key = Array(key)
        state = Array(0...255)
        var j: UInt8 = 0
        for i in 0..<256 {
            j = j &+ state[i] &+ key[i % key.count]
            state.swapAt(i, Int(j))
        }
    }

    mutating func process<D: Collection>(_ input: D) -> [UInt8] where D.Element == UInt8 {
        var output = [UInt8]()
        output.reserveCapacity(input.count)
        for byte in input {
            i = i &+ 1
            j = j &+ state[Int(i)]
            state.swapAt(Int(i), Int(j))
            let k = state[Int(state[Int(i)] &+ state[Int(j)])]
            output.append(byte ^ k)
        }
        return output
    }
}

enum Hash {
    static func hmacMD5(key: [UInt8], _ parts: [UInt8]...) -> [UInt8] {
        var mac = HMAC<Insecure.MD5>(key: SymmetricKey(data: key))
        for part in parts { mac.update(data: part) }
        return Array(mac.finalize())
    }

    static func md5(_ parts: [UInt8]...) -> [UInt8] {
        var digest = Insecure.MD5()
        for part in parts { digest.update(data: part) }
        return Array(digest.finalize())
    }

    static func sha256(_ parts: [UInt8]...) -> [UInt8] {
        var digest = SHA256()
        for part in parts { digest.update(data: part) }
        return Array(digest.finalize())
    }

    static func sha384(_ data: [UInt8]) -> [UInt8] { Array(SHA384.hash(data: data)) }
    static func sha512(_ data: [UInt8]) -> [UInt8] { Array(SHA512.hash(data: data)) }

    static func random(_ count: Int) -> [UInt8] {
        var generator = SystemRandomNumberGenerator()
        return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }
}
