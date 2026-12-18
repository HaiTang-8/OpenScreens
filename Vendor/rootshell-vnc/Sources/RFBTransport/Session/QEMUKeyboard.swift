import Foundation
import RFBProtocol

/// Key events for QEMU's VNC server: the console of a virtual machine under
/// QEMU, and so under Proxmox, libvirt and virt-manager.
///
/// QEMU's keyboard is a PC keyboard plugged into the virtual machine. A
/// keysym sent to it is looked up in a US keymap and pressed as that key,
/// but QEMU never presses Shift for it, so "!" typed on an on-screen
/// keyboard arrives as "1". Once QEMU has said it takes them, keys go by
/// their XT scan code instead (QEMU Extended Key Event, in the RFB
/// community specification):
///
/// - A key sent with its key code, from a hardware keyboard, goes as the key
///   in the same place on a PC keyboard, and the virtual machine's keyboard
///   layout decides what it types, as at any virtual machine's console.
/// - A modifier goes by what it means, so the modifier convention in use,
///   Command as Control for one, still holds.
/// - A character sent without a key code, from an on-screen keyboard or as a
///   password, goes as the key that types it on a US keyboard, QEMU's own
///   keymap, with Shift pressed around it when it needs Shift.
/// - A character no US key types goes as a keysym, which QEMU passes on only
///   when it was started with a keymap (`-k`) that has it.
struct QEMUKeyboard: Sendable {

    /// The Shift keys that are down, by keysym.
    private var shiftsDown: Set<UInt32> = []
    /// Characters that went down with a Shift added here, until they go up.
    private var shiftedByUs: Set<UInt32> = []

    /// The messages for an input event, or nil when it goes the usual way:
    /// a pointer event, or a character no US key types.
    mutating func messages(for event: ClientInputEvent) -> Data? {
        switch event {
        case let .key(down, keysym):
            return typed(keysym, down: down)
        case let .physicalKey(down, keysym, keyCode):
            if keysym == Self.capsLockKeysym {
                // A Mac's Caps Lock is reported down while it is on. A PC's
                // turns on or off each time the key is pressed.
                return Self.message(down: true, keysym: keysym, code: Self.capsLockCode)
                    + Self.message(down: false, keysym: keysym, code: Self.capsLockCode)
            }
            if Self.modifiers[keysym] == nil, let code = Self.macKeys[keyCode] {
                return Self.message(down: down, keysym: keysym, code: code)
            }
            return typed(keysym, down: down)
        case .pointer:
            return nil
        }
    }

    private mutating func typed(_ keysym: UInt32, down: Bool) -> Data? {
        if let code = Self.modifiers[keysym] ?? Self.specials[keysym] {
            if Self.shiftKeysyms.contains(keysym) {
                if down {
                    shiftsDown.insert(keysym)
                } else {
                    shiftsDown.remove(keysym)
                }
            }
            return Self.message(down: down, keysym: keysym, code: code)
        }
        guard let key = Self.usKey(for: keysym) else { return nil }
        if down {
            // A key that repeats goes down again without another Shift.
            if key.shift, shiftsDown.isEmpty, !shiftedByUs.contains(keysym) {
                shiftedByUs.insert(keysym)
                return Self.message(down: true, keysym: Self.shiftKeysym, code: Self.shiftCode)
                    + Self.message(down: true, keysym: keysym, code: key.code)
            }
            return Self.message(down: true, keysym: keysym, code: key.code)
        }
        var messages = Self.message(down: false, keysym: keysym, code: key.code)
        if shiftedByUs.remove(keysym) != nil {
            messages += Self.message(down: false, keysym: Self.shiftKeysym, code: Self.shiftCode)
        }
        return messages
    }

    private static func message(down: Bool, keysym: UInt32, code: UInt8) -> Data {
        ClientMessage.qemuExtendedKeyEvent(
            downFlag: down, keysym: keysym, keycode: UInt32(code)
        ).serialize()
    }

    // MARK: - Scan codes
    //
    // XT scan codes as QEMU takes them: a key whose code is prefixed with
    // 0xE0 has 0x80 added.

    private static let shiftKeysym: UInt32 = 0xFFE1
    private static let shiftCode: UInt8 = 0x2A
    private static let capsLockKeysym: UInt32 = 0xFFE5
    private static let capsLockCode: UInt8 = 0x3A
    private static let shiftKeysyms: Set<UInt32> = [0xFFE1, 0xFFE2]

    /// Modifiers, by the keysym they were sent as.
    static let modifiers: [UInt32: UInt8] = [
        0xFFE1: 0x2A, 0xFFE2: 0x36,   // Shift
        0xFFE3: 0x1D, 0xFFE4: 0x9D,   // Control
        0xFFE5: 0x3A,                 // Caps Lock
        0xFFE7: 0xDB, 0xFFE8: 0xDC,   // Meta: the Windows keys
        0xFFE9: 0x38, 0xFFEA: 0xB8,   // Alt, and right Alt (AltGr)
        0xFFEB: 0xDB, 0xFFEC: 0xDC,   // Super: the Windows keys
        0xFE03: 0xB8,                 // ISO_Level3_Shift: AltGr
        0xFF7E: 0xB8,                 // Mode_switch: AltGr
    ]

    /// Keys that type no character, by keysym.
    static let specials: [UInt32: UInt8] = [
        0xFF08: 0x0E,   // BackSpace
        0xFF09: 0x0F,   // Tab
        0xFE20: 0x0F,   // ISO_Left_Tab
        0xFF0D: 0x1C,   // Return
        0xFF13: 0xC6,   // Pause
        0xFF14: 0x46,   // Scroll_Lock
        0xFF15: 0x54,   // Sys_Req
        0xFF1B: 0x01,   // Escape
        0xFF50: 0xC7,   // Home
        0xFF51: 0xCB,   // Left
        0xFF52: 0xC8,   // Up
        0xFF53: 0xCD,   // Right
        0xFF54: 0xD0,   // Down
        0xFF55: 0xC9,   // Page_Up
        0xFF56: 0xD1,   // Page_Down
        0xFF57: 0xCF,   // End
        0xFF61: 0xB7,   // Print
        0xFF63: 0xD2,   // Insert
        0xFF67: 0xDD,   // Menu
        0xFF7F: 0x45,   // Num_Lock
        0xFF8D: 0x9C,   // KP_Enter
        0xFFAA: 0x37,   // KP_Multiply
        0xFFAB: 0x4E,   // KP_Add
        0xFFAD: 0x4A,   // KP_Subtract
        0xFFAE: 0x53,   // KP_Decimal
        0xFFAF: 0xB5,   // KP_Divide
        0xFFB0: 0x52, 0xFFB1: 0x4F, 0xFFB2: 0x50, 0xFFB3: 0x51, 0xFFB4: 0x4B,
        0xFFB5: 0x4C, 0xFFB6: 0x4D, 0xFFB7: 0x47, 0xFFB8: 0x48, 0xFFB9: 0x49,
        0xFFBE: 0x3B, 0xFFBF: 0x3C, 0xFFC0: 0x3D, 0xFFC1: 0x3E, 0xFFC2: 0x3F,   // F1–F5
        0xFFC3: 0x40, 0xFFC4: 0x41, 0xFFC5: 0x42, 0xFFC6: 0x43, 0xFFC7: 0x44,   // F6–F10
        0xFFC8: 0x57, 0xFFC9: 0x58,                                             // F11, F12
        0xFFFF: 0xD3,   // Delete
    ]

    /// The keys of a US keyboard that type characters: each key's scan code,
    /// what it types, and what it types with Shift.
    private static let usKeys: [(code: UInt8, plain: Character, shifted: Character)] = [
        (0x29, "`", "~"), (0x02, "1", "!"), (0x03, "2", "@"), (0x04, "3", "#"),
        (0x05, "4", "$"), (0x06, "5", "%"), (0x07, "6", "^"), (0x08, "7", "&"),
        (0x09, "8", "*"), (0x0A, "9", "("), (0x0B, "0", ")"), (0x0C, "-", "_"),
        (0x0D, "=", "+"),
        (0x10, "q", "Q"), (0x11, "w", "W"), (0x12, "e", "E"), (0x13, "r", "R"),
        (0x14, "t", "T"), (0x15, "y", "Y"), (0x16, "u", "U"), (0x17, "i", "I"),
        (0x18, "o", "O"), (0x19, "p", "P"), (0x1A, "[", "{"), (0x1B, "]", "}"),
        (0x2B, "\\", "|"),
        (0x1E, "a", "A"), (0x1F, "s", "S"), (0x20, "d", "D"), (0x21, "f", "F"),
        (0x22, "g", "G"), (0x23, "h", "H"), (0x24, "j", "J"), (0x25, "k", "K"),
        (0x26, "l", "L"), (0x27, ";", ":"), (0x28, "'", "\""),
        (0x2C, "z", "Z"), (0x2D, "x", "X"), (0x2E, "c", "C"), (0x2F, "v", "V"),
        (0x30, "b", "B"), (0x31, "n", "N"), (0x32, "m", "M"), (0x33, ",", "<"),
        (0x34, ".", ">"), (0x35, "/", "?"),
    ]

    private static let usLayout: [UInt32: (code: UInt8, shift: Bool)] = {
        var layout: [UInt32: (code: UInt8, shift: Bool)] = [0x20: (0x39, false)]
        for key in usKeys {
            if let plain = key.plain.unicodeScalars.first?.value {
                layout[plain] = (key.code, false)
            }
            if let shifted = key.shifted.unicodeScalars.first?.value {
                layout[shifted] = (key.code, true)
            }
        }
        return layout
    }()

    /// The US key that types a keysym's character, and whether it needs
    /// Shift. ASCII keysyms are the characters themselves, also when they
    /// come in the Unicode keysym form.
    static func usKey(for keysym: UInt32) -> (code: UInt8, shift: Bool)? {
        let character = keysym & 0xFF00_0000 == 0x0100_0000 ? keysym & 0x00FF_FFFF : keysym
        return usLayout[character]
    }

    /// macOS virtual key codes, by the key in the same place on a PC
    /// keyboard. Command is a Windows key and Option is Alt, right Option
    /// AltGr.
    static let macKeys: [UInt16: UInt8] = [
        0x00: 0x1E, 0x01: 0x1F, 0x02: 0x20, 0x03: 0x21, 0x04: 0x23, 0x05: 0x22,
        0x06: 0x2C, 0x07: 0x2D, 0x08: 0x2E, 0x09: 0x2F, 0x0A: 0x56, 0x0B: 0x30,
        0x0C: 0x10, 0x0D: 0x11, 0x0E: 0x12, 0x0F: 0x13, 0x10: 0x15, 0x11: 0x14,
        0x12: 0x02, 0x13: 0x03, 0x14: 0x04, 0x15: 0x05, 0x16: 0x07, 0x17: 0x06,
        0x18: 0x0D, 0x19: 0x0A, 0x1A: 0x08, 0x1B: 0x0C, 0x1C: 0x09, 0x1D: 0x0B,
        0x1E: 0x1B, 0x1F: 0x18, 0x20: 0x16, 0x21: 0x1A, 0x22: 0x17, 0x23: 0x19,
        0x24: 0x1C, 0x25: 0x26, 0x26: 0x24, 0x27: 0x28, 0x28: 0x25, 0x29: 0x27,
        0x2A: 0x2B, 0x2B: 0x33, 0x2C: 0x35, 0x2D: 0x31, 0x2E: 0x32, 0x2F: 0x34,
        0x30: 0x0F, 0x31: 0x39, 0x32: 0x29, 0x33: 0x0E, 0x35: 0x01,
        0x36: 0xDC, 0x37: 0xDB,   // Command: the Windows keys
        0x38: 0x2A, 0x39: 0x3A,
        0x3A: 0x38, 0x3D: 0xB8,   // Option: Alt; right Option: AltGr
        0x3B: 0x1D, 0x3C: 0x36, 0x3E: 0x9D,
        0x40: 0x68, 0x41: 0x53, 0x43: 0x37, 0x45: 0x4E, 0x47: 0x45,
        0x48: 0xB0, 0x49: 0xAE, 0x4A: 0xA0,   // volume up, down, mute
        0x4B: 0xB5, 0x4C: 0x9C, 0x4E: 0x4A, 0x4F: 0x69, 0x50: 0x6A, 0x51: 0x59,
        0x52: 0x52, 0x53: 0x4F, 0x54: 0x50, 0x55: 0x51, 0x56: 0x4B, 0x57: 0x4C,
        0x58: 0x4D, 0x59: 0x47, 0x5A: 0x6B, 0x5B: 0x48, 0x5C: 0x49,
        0x5D: 0x7D, 0x5E: 0x73, 0x5F: 0x7E,
        0x60: 0x3F, 0x61: 0x40, 0x62: 0x41, 0x63: 0x3D, 0x64: 0x42, 0x65: 0x43,
        0x67: 0x57, 0x69: 0x64, 0x6A: 0x67, 0x6B: 0x65, 0x6D: 0x44,
        0x6E: 0xDD, 0x6F: 0x58, 0x71: 0x66,
        0x72: 0xD2,   // Help: Insert
        0x73: 0xC7, 0x74: 0xC9, 0x75: 0xD3, 0x76: 0x3E, 0x77: 0xCF, 0x78: 0x3C,
        0x79: 0xD1, 0x7A: 0x3B, 0x7B: 0xCB, 0x7C: 0xCD, 0x7D: 0xD0, 0x7E: 0xC8,
    ]
}
