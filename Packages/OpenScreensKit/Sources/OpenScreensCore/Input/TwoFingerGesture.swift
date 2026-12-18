import CoreGraphics
import Foundation

/// What two fingers on a trackpad are doing, scrolling or pinching, decided
/// once for each time they are put down.
///
/// The same two fingers do both, and which it is only shows once they move:
/// a scroll carries them across the pad together, a pinch draws them apart
/// or together. No long scroll keeps its fingers exactly the same distance
/// apart, so fingers taken for a scroll stay a scroll until they are lifted.
/// Were the pinch allowed to take over, a scroll that drifted would stop
/// scrolling halfway and zoom whatever the pointer was over.
public struct TwoFingerGesture: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case undecided, scroll, pinch
    }

    public private(set) var kind = Kind.undecided
    /// The zoom steps already given for the pinch under way, in or out.
    private var stepsGiven = 0

    /// How far apart or together the fingers go, as a factor of where they
    /// were put down, before they are taken for a pinch.
    public static let pinchThreshold: CGFloat = 1.12
    /// How far apart or together they go for each step of zoom.
    public static let zoomStep: CGFloat = 1.25

    public init() {}

    /// The fingers have moved together far enough to be a pan. Returns
    /// whether they are a scroll, which they are unless they were already
    /// taken for a pinch.
    public mutating func panBegan() -> Bool {
        if kind == .undecided {
            kind = .scroll
        }
        return kind == .scroll
    }

    /// The distance between the fingers is now `scale` times what it was
    /// when they were put down.
    ///
    /// - Returns: How many steps to zoom by now: in for a positive number,
    ///   out for a negative one. Always nothing for fingers that are a
    ///   scroll.
    public mutating func spread(to scale: CGFloat) -> Int {
        guard scale.isFinite, scale > 0 else { return 0 }
        if kind == .undecided, abs(log(scale)) > log(Self.pinchThreshold) {
            kind = .pinch
        }
        guard kind == .pinch else { return 0 }
        let steps = Int(log(scale) / log(Self.zoomStep))
        defer { stepsGiven = steps }
        return steps - stepsGiven
    }

    /// The fingers have been lifted: the next ones are decided afresh.
    public mutating func end() {
        self = TwoFingerGesture()
    }
}
