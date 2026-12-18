import XCTest
import RFBProtocol
@testable import RFBTransport

/// QEMU's console takes keys by their XT scan code once it has acknowledged
/// the QEMU Extended Key Event pseudo-encoding.
final class QEMUKeyboardTests: XCTestCase {

    private static func key(_ down: Bool, _ keysym: UInt32, _ code: UInt32) -> Data {
        ClientMessage.qemuExtendedKeyEvent(downFlag: down, keysym: keysym, keycode: code).serialize()
    }

    // MARK: - Wire format

    func testTheMessageIsTwelveBytesWithTheScanCodeLast() {
        let message = MessageWriter.writeQEMUExtendedKeyEvent(downFlag: true, keysym: 0xFF53, keycode: 0xCD)
        XCTAssertEqual([UInt8](message), [255, 0, 0, 1, 0, 0, 0xFF, 0x53, 0, 0, 0, 0xCD])
        XCTAssertEqual(Encoding(rawValue: -258), .qemuExtendedKeyEvent)
        XCTAssertEqual(Encoding.qemuExtendedKeyEvent.rawValue, -258)
    }

    // MARK: - Keys

    func testAKeyFromAKeyboardGoesAsTheKeyInTheSamePlace() {
        var keyboard = QEMUKeyboard()
        // On an AZERTY keyboard 'a' is where a US keyboard has 'q'.
        XCTAssertEqual(
            keyboard.messages(for: .physicalKey(downFlag: true, key: 0x61, keyCode: 0x0C)),
            Self.key(true, 0x61, 0x10))
        // Right arrow is a key with the 0xE0 prefix.
        XCTAssertEqual(
            keyboard.messages(for: .physicalKey(downFlag: false, key: 0xFF53, keyCode: 0x7C)),
            Self.key(false, 0xFF53, 0xCD))
    }

    func testAModifierGoesByWhatItMeans() {
        var keyboard = QEMUKeyboard()
        // Command sent as Control is Control, not a Windows key.
        XCTAssertEqual(
            keyboard.messages(for: .physicalKey(downFlag: true, key: 0xFFE3, keyCode: 0x37)),
            Self.key(true, 0xFFE3, 0x1D))
    }

    func testCapsLockFromAMacKeyboardIsAPressEachTimeItChanges() {
        var keyboard = QEMUKeyboard()
        let press = Self.key(true, 0xFFE5, 0x3A) + Self.key(false, 0xFFE5, 0x3A)
        XCTAssertEqual(keyboard.messages(for: .physicalKey(downFlag: true, key: 0xFFE5, keyCode: 57)), press)
        XCTAssertEqual(keyboard.messages(for: .physicalKey(downFlag: false, key: 0xFFE5, keyCode: 57)), press)
    }

    func testATypedCharacterThatNeedsShiftGetsIt() {
        var keyboard = QEMUKeyboard()
        XCTAssertEqual(
            keyboard.messages(for: .key(downFlag: true, key: 0x21)),   // !
            Self.key(true, 0xFFE1, 0x2A) + Self.key(true, 0x21, 0x02))
        XCTAssertEqual(
            keyboard.messages(for: .key(downFlag: false, key: 0x21)),
            Self.key(false, 0x21, 0x02) + Self.key(false, 0xFFE1, 0x2A))
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0x61)), Self.key(true, 0x61, 0x1E))
        XCTAssertEqual(
            keyboard.messages(for: .key(downFlag: true, key: 0x41)),   // A
            Self.key(true, 0xFFE1, 0x2A) + Self.key(true, 0x41, 0x1E))
    }

    func testShiftThatIsHeldAlreadyIsNotPressedAgain() {
        var keyboard = QEMUKeyboard()
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0xFFE1)), Self.key(true, 0xFFE1, 0x2A))
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0x40)), Self.key(true, 0x40, 0x03))   // @
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: false, key: 0x40)), Self.key(false, 0x40, 0x03))
    }

    func testARepeatingKeyIsShiftedOnce() {
        var keyboard = QEMUKeyboard()
        _ = keyboard.messages(for: .key(downFlag: true, key: 0x7C))   // |
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0x7C)), Self.key(true, 0x7C, 0x2B))
        XCTAssertEqual(
            keyboard.messages(for: .key(downFlag: false, key: 0x7C)),
            Self.key(false, 0x7C, 0x2B) + Self.key(false, 0xFFE1, 0x2A))
    }

    func testUnicodeKeysymsForASCIIAreTheCharacters() {
        var keyboard = QEMUKeyboard()
        XCTAssertEqual(
            keyboard.messages(for: .key(downFlag: true, key: 0x0100_003A)),   // :
            Self.key(true, 0xFFE1, 0x2A) + Self.key(true, 0x0100_003A, 0x27))
    }

    func testACharacterNoUSKeyTypesGoesAsAKeysym() {
        var keyboard = QEMUKeyboard()
        XCTAssertNil(keyboard.messages(for: .key(downFlag: true, key: 0x0100_015F)))   // ş
        XCTAssertNil(keyboard.messages(for: .pointer(buttonMask: 1, x: 2, y: 3)))
    }

    func testKeysThatTypeNothingHaveTheirOwnCodes() {
        var keyboard = QEMUKeyboard()
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0xFF0D)), Self.key(true, 0xFF0D, 0x1C))
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0xFFFF)), Self.key(true, 0xFFFF, 0xD3))
        XCTAssertEqual(keyboard.messages(for: .key(downFlag: true, key: 0xFFEB)), Self.key(true, 0xFFEB, 0xDB))
    }

    func testEveryMacKeyHasADifferentPlace() {
        var seen: [UInt8: UInt16] = [:]
        for (macKey, code) in QEMUKeyboard.macKeys {
            XCTAssertNil(seen[code], "Mac keys \(macKey) and \(seen[code] ?? 0) both map to \(code)")
            seen[code] = macKey
        }
    }

    // MARK: - Over a connection

    func testOnlyQEMUIsOfferedKeysByScanCode() async throws {
        let qemu = try await connect(name: "QEMU (vm)")
        let offeredToQEMU = await qemu.connection.sentBytes()
        XCTAssertTrue(Self.contains(Self.offer, in: offeredToQEMU))
        await qemu.session.disconnect()

        let other = try await connect(name: "QEMU-like")
        let offeredToOther = await other.connection.sentBytes()
        XCTAssertFalse(Self.contains(Self.offer, in: offeredToOther))
        await other.session.disconnect()
    }

    func testOnceQEMUAcknowledgesItKeysGoByScanCode() async throws {
        let (session, connection) = try await connect(name: "QEMU")
        let events = session.events
        await connection.enqueueServerBytes(Self.acknowledgement)
        let acknowledged = await Self.waitForScanCodes(in: events)
        XCTAssertTrue(acknowledged)

        try await session.sendKeyEvent(downFlag: true, key: 0x21)
        try await session.sendInputEvents([.key(downFlag: false, key: 0x21)])
        let expected = Self.key(true, 0xFFE1, 0x2A) + Self.key(true, 0x21, 0x02)
            + Self.key(false, 0x21, 0x02) + Self.key(false, 0xFFE1, 0x2A)
        let sent = await connection.sentBytes()
        XCTAssertTrue(Self.contains(expected, in: sent))
        await session.disconnect()
    }

    // MARK: - Helpers

    /// The pseudo-encoding in a SetEncodings list: -258, big-endian.
    private static let offer = Data([0xFF, 0xFF, 0xFE, 0xFE])

    /// A FramebufferUpdate with one empty rectangle of encoding -258.
    private static let acknowledgement = Data([
        0, 0, 0, 1,
        0, 0, 0, 0, 0x02, 0x80, 0x01, 0xE0,
        0xFF, 0xFF, 0xFE, 0xFE,
    ])

    private func connect(name: String) async throws -> (session: TransportSession, connection: ScriptedRFBConnection) {
        let connection = ScriptedRFBConnection()
        var script = Data("RFB 003.008\n".utf8)
        script.append(contentsOf: [1, SecurityType.none.rawValue])
        script.append(contentsOf: [0, 0, 0, 0])
        script.append(contentsOf: [0x02, 0x80, 0x01, 0xE0])   // 640 by 480
        script.append(PixelFormat.bgra8888.wireBytes())
        let nameBytes = Data(name.utf8)
        script.append(contentsOf: withUnsafeBytes(of: UInt32(nameBytes.count).bigEndian) { Array($0) })
        script.append(nameBytes)
        await connection.enqueueServerBytes(script)
        let session = TransportSession(
            host: "qemu.test", port: 5900, password: "",
            preferredEncodings: [.raw], connection: connection)
        try await session.connect()
        return (session, connection)
    }

    private static func waitForScanCodes(in events: AsyncStream<SessionEvent>) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await event in events {
                    if case .takesScanCodes = event { return true }
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(10))
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }

    private static func contains(_ pattern: Data, in data: Data) -> Bool {
        let pattern = [UInt8](pattern)
        let bytes = [UInt8](data)
        guard !pattern.isEmpty, pattern.count <= bytes.count else { return false }
        return (0...(bytes.count - pattern.count)).contains { Array(bytes[$0..<($0 + pattern.count)]) == pattern }
    }
}
