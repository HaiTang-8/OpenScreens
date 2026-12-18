import Foundation

/// Share Control and Share Data PDUs: the slow path of an RDP session, on
/// the I/O channel. Capability exchange, finalization, and the data PDUs
/// the server sends that have no fast-path form.
enum SharePDU {

    enum ControlType: UInt16 {
        case demandActive = 0x1
        case confirmActive = 0x3
        case deactivateAll = 0x6
        case data = 0x7
        case serverRedirect = 0xA
    }

    enum DataType: UInt8 {
        case update = 0x02
        case control = 0x14
        case pointer = 0x1B
        case input = 0x1C
        case synchronize = 0x1F
        case refreshRect = 0x21
        case playSound = 0x22
        case suppressOutput = 0x23
        case shutdownRequest = 0x24
        case shutdownDenied = 0x25
        case saveSessionInfo = 0x26
        case fontList = 0x27
        case fontMap = 0x28
        case setKeyboardIndicators = 0x29
        case bitmapCachePersistentList = 0x2B
        case setKeyboardIMEStatus = 0x2D
        case setErrorInfo = 0x2F
        case arcStatus = 0x32
        case statusInfo = 0x36
        case monitorLayout = 0x37
        case frameAcknowledge = 0x38
    }

    /// The server's channel, which share PDUs name as their originator.
    static let serverChannel: UInt16 = 0x03EA

    // MARK: Writing

    static func control(_ type: ControlType, source: UInt16, _ body: [UInt8]) -> [UInt8] {
        var w = WireWriter(capacity: body.count + 6)
        w.u16le(UInt16(body.count + 6))
        w.u16le(type.rawValue | 0x10)
        w.u16le(source)
        w.bytes(body)
        return Array(w.data)
    }

    static func data(_ type: DataType, shareID: UInt32, source: UInt16, _ body: [UInt8]) -> [UInt8] {
        var w = WireWriter(capacity: body.count + 12)
        w.u32le(shareID)
        w.u8(0)
        w.u8(0x01)                       // STREAM_LOW
        w.u16le(UInt16(body.count + 4))
        w.u8(type.rawValue)
        w.u8(0)                          // not compressed
        w.u16le(0)
        w.bytes(body)
        return control(.data, source: source, Array(w.data))
    }

    static func confirmActive(shareID: UInt32, source: UInt16, capabilities: (count: Int, bytes: [UInt8])) -> [UInt8] {
        let descriptor = Array("MSTSC".utf8) + [0]
        var w = WireWriter(capacity: capabilities.bytes.count + 32)
        w.u32le(shareID)
        w.u16le(serverChannel)
        w.u16le(UInt16(descriptor.count))
        w.u16le(UInt16(capabilities.bytes.count + 4))
        w.bytes(descriptor)
        w.u16le(UInt16(capabilities.count))
        w.u16le(0)
        w.bytes(capabilities.bytes)
        return control(.confirmActive, source: source, Array(w.data))
    }

    static func synchronize(shareID: UInt32, source: UInt16) -> [UInt8] {
        var w = WireWriter(capacity: 4)
        w.u16le(1)
        w.u16le(serverChannel)
        return data(.synchronize, shareID: shareID, source: source, Array(w.data))
    }

    static func controlAction(_ action: UInt16, shareID: UInt32, source: UInt16) -> [UInt8] {
        var w = WireWriter(capacity: 8)
        w.u16le(action)
        w.u16le(0)
        w.u32le(0)
        return data(.control, shareID: shareID, source: source, Array(w.data))
    }

    static let cooperate: UInt16 = 0x0004
    static let requestControl: UInt16 = 0x0001

    static func fontList(shareID: UInt32, source: UInt16) -> [UInt8] {
        var w = WireWriter(capacity: 8)
        w.u16le(0)
        w.u16le(0)
        w.u16le(0x0003)                  // FONTLIST_FIRST | FONTLIST_LAST
        w.u16le(0x0032)
        return data(.fontList, shareID: shareID, source: source, Array(w.data))
    }

    static func refreshRect(
        shareID: UInt32, source: UInt16, left: Int, top: Int, right: Int, bottom: Int
    ) -> [UInt8] {
        var w = WireWriter(capacity: 12)
        w.u8(1)
        w.zeros(3)
        w.u16le(UInt16(left)); w.u16le(UInt16(top))
        w.u16le(UInt16(right)); w.u16le(UInt16(bottom))
        return data(.refreshRect, shareID: shareID, source: source, Array(w.data))
    }

    /// Asks the server to stop sending the picture, or to start again over
    /// the whole desktop.
    static func suppressOutput(
        shareID: UInt32, source: UInt16, allowUpdates: Bool, width: Int, height: Int
    ) -> [UInt8] {
        var w = WireWriter(capacity: 12)
        w.u8(allowUpdates ? 1 : 0)
        w.zeros(3)
        if allowUpdates {
            w.u16le(0); w.u16le(0)
            w.u16le(UInt16(width - 1)); w.u16le(UInt16(height - 1))
        }
        return data(.suppressOutput, shareID: shareID, source: source, Array(w.data))
    }

    static func frameAcknowledge(shareID: UInt32, source: UInt16, frame: UInt32) -> [UInt8] {
        var w = WireWriter(capacity: 4)
        w.u32le(frame)
        return data(.frameAcknowledge, shareID: shareID, source: source, Array(w.data))
    }

    static func shutdownRequest(shareID: UInt32, source: UInt16) -> [UInt8] {
        data(.shutdownRequest, shareID: shareID, source: source, [])
    }

    // MARK: Reading

    struct DemandActive {
        var shareID: UInt32
        var capabilities: Capabilities.Server
    }

    enum Incoming {
        case demandActive(DemandActive)
        case deactivateAll
        case data(type: UInt8, body: Data)
        case redirect
        case other(UInt16)
    }

    /// One or more share control PDUs, which a server may send together in
    /// one MCS packet.
    static func parse(_ packet: Data) throws -> [Incoming] {
        var result: [Incoming] = []
        var r = WireReader(packet)
        while r.remaining >= 4 {
            let totalLength = Int(try r.u16le("a share control header"))
            if totalLength == 0x8000 {
                // A flow PDU: eight bytes, nothing in them for a client.
                try r.skip(min(6, r.remaining))
                continue
            }
            guard totalLength >= 4, totalLength - 2 <= r.remaining else {
                throw RDPError.truncated("a share control PDU of \(totalLength) bytes")
            }
            var pdu = try r.sub(totalLength - 2, "a share control PDU")
            let type = try pdu.u16le("a share control PDU type") & 0x0F
            if pdu.remaining >= 2 { _ = try pdu.u16le() }  // source
            switch ControlType(rawValue: type) {
            case .demandActive:
                let shareID = try pdu.u32le("the share id")
                let descriptorLength = Int(try pdu.u16le())
                _ = try pdu.u16le()
                try pdu.skip(descriptorLength, "the source descriptor")
                let count = Int(try pdu.u16le())
                _ = try pdu.u16le()
                let capabilities = try Capabilities.Server.parse(&pdu, count: count)
                result.append(.demandActive(DemandActive(shareID: shareID, capabilities: capabilities)))
            case .deactivateAll:
                result.append(.deactivateAll)
            case .data:
                _ = try pdu.u32le("the share id")
                _ = try pdu.u8()
                _ = try pdu.u8()
                _ = try pdu.u16le()
                let dataType = try pdu.u8("the data PDU type")
                let compression = try pdu.u8()
                _ = try pdu.u16le()
                guard compression & 0x20 == 0 else {
                    throw RDPError.unsupported("a compressed data PDU")
                }
                result.append(.data(type: dataType, body: pdu.rest()))
            case .serverRedirect:
                result.append(.redirect)
            default:
                result.append(.other(type))
            }
        }
        return result
    }
}

/// The licensing PDU the server sends before the capability exchange.
enum Licensing {

    enum Outcome: Equatable {
        /// Nothing more to do: the client is licensed, or needs no licence.
        case done
        /// The server wants a licence exchange.
        case licenceRequested
    }

    static func parse(_ packet: Data) throws -> Outcome {
        var r = WireReader(packet)
        _ = try r.u16le("the security header")
        _ = try r.u16le("the security header")
        let messageType = try r.u8("the licensing message type")
        _ = try r.u8()
        _ = try r.u16le()
        switch messageType {
        case 0xFF:  // ERROR_ALERT
            let code = try r.u32le("the licensing error")
            // STATUS_VALID_CLIENT, which is how a server says "no licence
            // needed" — and any other alert ends licensing too.
            _ = code
            return .done
        case 0x03, 0x04:  // NEW_LICENSE, UPGRADE_LICENSE
            return .done
        default:
            return .licenceRequested
        }
    }

    /// Whether a packet on the I/O channel is a licensing PDU rather than a
    /// share control PDU.
    static func isLicensing(_ packet: Data) -> Bool {
        guard packet.count >= 4 else { return false }
        let flags = UInt16(packet[packet.startIndex]) | UInt16(packet[packet.startIndex + 1]) << 8
        let second = UInt16(packet[packet.startIndex + 2]) | UInt16(packet[packet.startIndex + 3]) << 8
        if second == 0x0011 { return false }  // a Demand Active
        return flags & 0x0080 != 0
    }
}
