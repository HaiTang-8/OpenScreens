import Foundation

/// A gesture of a Mac's own trackpad, carried in Apple's input-event message
/// (type 23) the way Apple's viewer sends it, for the remote Mac to post as
/// the gesture event its own trackpad would have made.
///
/// Read from what Screen Sharing's viewer builds and what screensharingd and
/// its agent post for each subtype on macOS 27.2:
///
/// - **Pinch** (subtype 3) and **turn** (subtype 5), version 2, 36 bytes:
///   an f64 amount, x and y, then a u64 phase and a u64 mask. The Mac posts
///   a gesture event of HID type 8 (zoom) or 5 (rotation) with the amount in
///   field 113 or 114, the phase in field 132 and the mask in field 133.
///   AppKit turns them into `NSEvent`s of type magnify and rotate.
/// - **Smart zoom** (subtype 4), the two-finger double tap, and **Look Up**
///   (subtype 7), the three-finger tap: x and y only, 12 bytes.
///
/// The server keeps no state from one message to the next: each is posted as
/// it comes, and a gesture's phase travels in its own messages. A pinch or a
/// turn has to be sent inside a gesture series of type 6 (see
/// ``AppleGestureEvent/SourceSubtype/twoFingerSeries``), or the Mac drops it
/// before any app sees it. That was found by sending them to a window that
/// logs what it gets, on macOS 27.2.
public enum AppleTrackpadGesture: Sendable, Equatable {
    /// Pinch to zoom: how much larger since the last event (0.01 is 1%
    /// larger, negative is smaller), and where the gesture is.
    case magnify(Double, phase: AppleScrollEvent.Phase, x: UInt16, y: UInt16)
    /// Two fingers turning: degrees since the last event, anticlockwise
    /// positive.
    case rotate(Double, phase: AppleScrollEvent.Phase, x: UInt16, y: UInt16)
    /// A two-finger double tap: zoom in on what is there, or back out.
    case smartMagnify(x: UInt16, y: UInt16)
    /// A three-finger tap: look up the word or thing that is there.
    case lookUp(x: UInt16, y: UInt16)

    public static let messageType: UInt8 = 0x17

    public static let magnifySubtype: UInt16 = 3
    public static let smartMagnifySubtype: UInt16 = 4
    public static let rotateSubtype: UInt16 = 5
    public static let lookUpSubtype: UInt16 = 7

    /// What goes in a pinch's or a turn's field 133. Nothing in AppKit reads
    /// it; 4 is what the server itself puts there for a pinch sent without.
    public static let gestureMask: UInt64 = 4
}
