import CGtk

/// Where a key is, for the shortcuts that go by a key's place.
///
/// GTK reports each key's evdev code, plus 8, beside the keysym it types.
/// The Remote Desktop client places keys by macOS virtual key code, so the
/// keys of the main block are named that way here.
enum Keys {
    /// The keysym to send for a key GTK reports. A character outside
    /// Latin-1 comes from GTK as one of X's older keysyms, such as 0x1BA for
    /// "ş"; it goes as the Unicode keysym the client types characters by.
    static func keysym(_ keyval: UInt32) -> UInt32 {
        if keyval < 0x100 || keyval >= 0x0100_0000 || keyval >= 0xFE00 { return keyval }
        let character = gdk_keyval_to_unicode(keyval)
        return character == 0 ? keyval : 0x0100_0000 | character
    }

    static func macKeyCode(gtkKeycode: UInt32) -> UInt16? {
        guard gtkKeycode >= 8 else { return nil }
        return evdevToMac[gtkKeycode - 8]
    }

    private static let evdevToMac: [UInt32: UInt16] = [
        1: 0x35,                                                    // Escape
        2: 0x12, 3: 0x13, 4: 0x14, 5: 0x15, 6: 0x17, 7: 0x16,       // 1 to 6
        8: 0x1A, 9: 0x1C, 10: 0x19, 11: 0x1D, 12: 0x1B, 13: 0x18,   // 7 to 0, - =
        14: 0x33, 15: 0x30,                                         // Backspace, Tab
        16: 0x0C, 17: 0x0D, 18: 0x0E, 19: 0x0F, 20: 0x11, 21: 0x10, // Q W E R T Y
        22: 0x20, 23: 0x22, 24: 0x1F, 25: 0x23, 26: 0x21, 27: 0x1E, // U I O P [ ]
        28: 0x24,                                                   // Return
        30: 0x00, 31: 0x01, 32: 0x02, 33: 0x03, 34: 0x05, 35: 0x04, // A S D F G H
        36: 0x26, 37: 0x28, 38: 0x25, 39: 0x29, 40: 0x27, 41: 0x32, // J K L ; ' `
        43: 0x2A,                                                   // backslash
        44: 0x06, 45: 0x07, 46: 0x08, 47: 0x09, 48: 0x0B, 49: 0x2D, // Z X C V B N
        50: 0x2E, 51: 0x2B, 52: 0x2F, 53: 0x2C,                     // M , . /
        57: 0x31,                                                   // Space
        86: 0x0A,                                                   // the key beside left Shift
    ]
}
