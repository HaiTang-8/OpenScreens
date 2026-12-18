import Foundation

/// Gesture envelope defined around precise
/// scroll-wheel records.
///
/// `RFBPostGestureEventStart` and `RFBPostGestureEventEnd` serialize these as
/// type-23 input events with subtypes 1 and 2. The source subtype is the public
/// `NSEventSubtypeTouch` value used for trackpad/touch gestures.
public struct AppleGestureEvent: Sendable, Equatable {
    public static let messageType: UInt8 = 0x17
    public static let payloadByteCount: UInt16 = 12
    public static let wireByteCount = 16
    public static let inputEventVersion: UInt16 = 1

    public enum Kind: UInt16, Sendable {
        case began = 1
        case ended = 2
    }

    /// What the begin or end event says the gesture is: CGEvent field 117,
    /// which the server passes on as it is and AppKit keeps as the event's
    /// subtype.
    public struct SourceSubtype: RawRepresentable, Sendable, Equatable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        /// `NSEventSubtypeTouch`.
        public static let touch = SourceSubtype(rawValue: 3)
        /// The series a trackpad's two fingers open, HID gesture type 6, a
        /// scroll's. A pinch or a turn sent inside it reaches the Mac's apps;
        /// on its own, or in a series of type 3, 5 or 8, macOS 27.2 drops it.
        public static let twoFingerSeries = SourceSubtype(rawValue: 6)
    }

    public let kind: Kind
    public let sourceSubtype: SourceSubtype
    public let x: UInt16
    public let y: UInt16

    public init(
        kind: Kind,
        sourceSubtype: SourceSubtype = .touch,
        x: UInt16,
        y: UInt16
    ) {
        self.kind = kind
        self.sourceSubtype = sourceSubtype
        self.x = x
        self.y = y
    }
}
