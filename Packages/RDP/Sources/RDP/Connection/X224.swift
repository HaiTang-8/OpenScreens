import Foundation

/// TPKT (RFC 1006) and the X.224 class 0 transport RDP runs on, with the
/// negotiation of security that the first two PDUs carry.
enum X224 {

    struct Protocols: OptionSet, Sendable {
        let rawValue: UInt32
        /// TLS.
        static let ssl = Protocols(rawValue: 0x01)
        /// CredSSP: TLS and Network Level Authentication.
        static let hybrid = Protocols(rawValue: 0x02)
        static let rdstls = Protocols(rawValue: 0x04)
        /// CredSSP, and the server says whether the account may connect
        /// before anything else happens.
        static let hybridEx = Protocols(rawValue: 0x08)
    }

    /// Flags of the server's negotiation response.
    struct ResponseFlags: OptionSet, Sendable {
        let rawValue: UInt8
        static let extendedClientData = ResponseFlags(rawValue: 0x01)
        static let graphicsPipeline = ResponseFlags(rawValue: 0x02)
        static let restrictedAdmin = ResponseFlags(rawValue: 0x08)
        static let redirectedAuthentication = ResponseFlags(rawValue: 0x10)
    }

    /// TPKT header around a payload.
    static func tpkt(_ payload: [UInt8]) -> Data {
        let length = payload.count + 4
        var data = Data([0x03, 0x00, UInt8(length >> 8), UInt8(length & 0xFF)])
        data.append(contentsOf: payload)
        return data
    }

    /// An X.224 Data TPDU around a payload, in a TPKT.
    static func data(_ payload: [UInt8]) -> Data {
        tpkt([0x02, 0xF0, 0x80] + payload)
    }

    /// The Connection Request, with a cookie that load balancers route by
    /// and the protocols the client can do.
    static func connectionRequest(cookie: String?, protocols: Protocols) -> Data {
        var body: [UInt8] = []
        if let cookie, !cookie.isEmpty {
            body += Array("Cookie: mstshash=\(cookie)\r\n".utf8)
        }
        // RDP_NEG_REQ
        var negotiation = WireWriter(capacity: 8)
        negotiation.u8(0x01)
        negotiation.u8(0x00)
        negotiation.u16le(8)
        negotiation.u32le(protocols.rawValue)
        body += Array(negotiation.data)
        // LI counts the header after itself: code, two references, class.
        let header: [UInt8] = [UInt8(6 + body.count), 0xE0, 0x00, 0x00, 0x00, 0x00, 0x00]
        return tpkt(header + body)
    }

    enum Confirm: Equatable {
        case selected(Protocols, flags: ResponseFlags)
        case failed(RDPError.NegotiationFailure)
        /// A server too old to negotiate: plain RDP security only.
        case noNegotiation
    }

    static func parseConnectionConfirm(_ packet: Data) throws -> Confirm {
        var r = WireReader(packet)
        let lengthIndicator = Int(try r.u8("the X.224 length"))
        let code = try r.u8("the X.224 code")
        guard code & 0xF0 == 0xD0 else {
            throw RDPError.malformed("the server did not confirm the connection")
        }
        try r.skip(5, "the X.224 header")
        guard lengthIndicator >= 6 + 8, r.remaining >= 8 else { return .noNegotiation }
        let type = try r.u8()
        let flags = try r.u8()
        _ = try r.u16le()
        let value = try r.u32le()
        switch type {
        case 0x02:
            return .selected(Protocols(rawValue: value), flags: ResponseFlags(rawValue: flags))
        case 0x03:
            return .failed(RDPError.NegotiationFailure(rawValue: value) ?? .unknown)
        default:
            throw RDPError.malformed("the negotiation response has type \(type)")
        }
    }

    /// The payload of an X.224 Data TPDU.
    static func parseData(_ packet: Data) throws -> Data {
        var r = WireReader(packet)
        let lengthIndicator = Int(try r.u8("the X.224 length"))
        let code = try r.u8("the X.224 code")
        guard code == 0xF0 else {
            if code & 0xF0 == 0x80 {
                // Disconnect Request.
                throw RDPError.connectionClosed
            }
            throw RDPError.malformed(String(format: "an X.224 TPDU of type 0x%02x", code))
        }
        try r.skip(lengthIndicator - 1, "the X.224 header")
        return r.rest()
    }
}
