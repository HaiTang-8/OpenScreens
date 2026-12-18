import CoreGraphics
import Foundation

/// A finger on a trackpad surface: which one it is, and where.
public struct TrackpadTouch: Equatable, Sendable {
    public var id: Int
    public var location: CGPoint

    public init(id: Int, location: CGPoint) {
        self.id = id
        self.location = location
    }
}

/// Where a continuous gesture is.
public enum TrackpadPhase: Equatable, Sendable {
    case began, changed, ended, cancelled
}

/// What fingers on a trackpad surface mean, the way a Mac's own trackpad
/// takes them.
public enum TrackpadAction: Equatable, Sendable {
    /// One finger moved the pointer by this much, over this time.
    case move(CGSize, interval: TimeInterval)
    /// A tap: a click with this button where the pointer is.
    case click(PointerButton)
    /// The button went down for a drag, by a tap and a half or a press held
    /// still. Moves follow, then ``buttonUp``.
    case buttonDown
    case buttonUp
    /// Two fingers moving together. A scroll ends with the speed the
    /// fingers were going at when they left, for the content to coast on.
    case scroll(CGSize, phase: TrackpadPhase, releaseVelocity: CGSize)
    /// Two fingers drawn apart or together: how much larger, as a fraction
    /// (0.02 is 2% larger), since the last.
    case magnify(CGFloat, phase: TrackpadPhase)
    /// Two fingers turning: degrees since the last, anticlockwise positive.
    case rotate(CGFloat, phase: TrackpadPhase)
    /// Three fingers tapped: look up what the pointer is on.
    case lookUp
    /// Three or more fingers swiping: how far they have gone since they
    /// started, along the one axis the swipe was taken to be on.
    case swipe(fingers: Int, translation: CGSize, phase: TrackpadPhase, axis: TrackpadSwipeAxis)
}

public enum PointerButton: Equatable, Sendable {
    case left, right
}

public enum TrackpadSwipeAxis: Equatable, Sendable {
    case horizontal, vertical
}

/// Turns raw touches on a trackpad surface into a Mac's trackpad gestures.
///
/// One state machine sees every finger, rather than a set of gesture
/// recognisers that each see some and race to claim them. That is what
/// keeps a gesture what it started as:
///
/// - Two fingers are a scroll, a pinch or a turn, decided once, by which of
///   the three their movement is mostly made of, and kept until they lift.
///   A scroll that drifts apart does not start zooming halfway.
/// - When the fingers of a two- or three-finger gesture lift one after the
///   other, the ones still down do nothing until all are up: the last finger
///   off does not move the pointer, nor stop the content coasting.
/// - A tap is short and still. One that moves is a movement, however short.
public struct TrackpadGestureModel: Sendable {
    public struct Tuning: Sendable, Equatable {
        /// How far a finger may wander and still be tapping, in points.
        public var tapSlop: CGFloat = 8
        /// How long a tap may last.
        public var tapDuration: TimeInterval = 0.3
        /// How soon after a tap a press and move drags.
        public var tapAndAHalfWindow: TimeInterval = 0.3
        /// How long a still press takes to become a drag.
        public var holdDuration: TimeInterval = 0.45
        /// How far two fingers move before what they do is decided.
        public var twoFingerDecision: CGFloat = 10
        /// How far three fingers move before they are a swipe.
        public var swipeDecision: CGFloat = 14

        public init() {}
    }

    public var tuning: Tuning

    private enum TwoFingerKind: Equatable {
        case undecided, scroll, pinch, rotate
    }

    private enum State: Equatable {
        case idle
        /// One finger down, not yet a movement or a drag.
        case pressing(id: Int, start: CGPoint, last: CGPoint, since: TimeInterval, afterTap: Bool)
        /// One finger moving the pointer, or dragging with the button down.
        case moving(id: Int, last: CGPoint, lastTime: TimeInterval, dragging: Bool)
        /// Two fingers.
        case two(TwoFingers)
        /// Three or more fingers.
        case many(ManyFingers)
        /// A gesture has ended and fingers are still down: they are ignored
        /// until they lift.
        case finishing
    }

    private struct TwoFingers: Equatable {
        var ids: [Int]
        var kind: TwoFingerKind = .undecided
        var startCentroid: CGPoint
        var startSpan: CGFloat
        var startAngle: CGFloat
        var lastCentroid: CGPoint
        var lastSpan: CGFloat
        var lastAngle: CGFloat
        var since: TimeInterval
        var moved: Bool = false
        var turnedPastStart: CGFloat = 0
    }

    private struct ManyFingers: Equatable {
        var count: Int
        var startCentroid: CGPoint
        var since: TimeInterval
        var axis: TrackpadSwipeAxis?
        var moved = false
    }

    private var state = State.idle
    /// Every finger down now.
    private var touches: [Int: CGPoint] = [:]
    /// The most fingers down at once in the gesture under way.
    private var mostFingers = 0
    private var lastTapEnd: (time: TimeInterval, location: CGPoint)?
    private var velocity = ReleaseVelocityTracker()

    public init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    /// When a still press turns into a drag, if one is being waited for: the
    /// surface calls ``tick(at:)`` then.
    public var holdDeadline: TimeInterval? {
        if case .pressing(_, _, _, let since, _) = state {
            return since + tuning.holdDuration
        }
        return nil
    }

    /// Whether the button is down for a drag.
    public var isDragging: Bool {
        if case .moving(_, _, _, true) = state { return true }
        return false
    }

    // MARK: Touches

    public mutating func touchesBegan(_ began: [TrackpadTouch], at time: TimeInterval) -> [TrackpadAction] {
        for touch in began {
            touches[touch.id] = touch.location
        }
        mostFingers = max(mostFingers, touches.count)

        switch state {
        case .idle:
            if touches.count == 1, let touch = began.first {
                let afterTap = lastTapEnd.map {
                    time - $0.time <= tuning.tapAndAHalfWindow
                        && distance($0.location, touch.location) < 60
                } ?? false
                state = .pressing(id: touch.id, start: touch.location, last: touch.location, since: time, afterTap: afterTap)
            } else {
                startMultiple(at: time)
            }
        case .pressing:
            startMultiple(at: time)
        case .moving(_, _, _, let dragging):
            // A finger added while dragging is a hand resting on the pad.
            if !dragging {
                startMultiple(at: time)
            }
        case .two(var two):
            if touches.count >= 3, two.kind == .undecided, !two.moved {
                // The third finger came a moment after the other two.
                startMultiple(at: time)
            } else {
                // A finger added to a decided gesture changes nothing.
                two.ids = Array(two.ids.prefix(2))
                state = .two(two)
            }
        case .many(var many):
            if !many.moved {
                many.count = max(many.count, touches.count)
                many.startCentroid = centroid(of: Array(touches.values))
                state = .many(many)
            }
        case .finishing:
            break
        }
        // Putting fingers down does nothing by itself: what they do shows
        // when they move or lift.
        return []
    }

    public mutating func touchesMoved(_ moved: [TrackpadTouch], at time: TimeInterval) -> [TrackpadAction] {
        for touch in moved where touches[touch.id] != nil {
            touches[touch.id] = touch.location
        }
        switch state {
        case .idle, .finishing:
            return []
        case .pressing(let id, let start, _, let since, let afterTap):
            guard let location = touches[id] else { return [] }
            guard distance(location, start) > tuning.tapSlop else {
                state = .pressing(id: id, start: start, last: location, since: since, afterTap: afterTap)
                return []
            }
            // A press that moves is a movement: of the pointer, or a drag
            // when it came straight after a tap.
            var actions: [TrackpadAction] = []
            if afterTap {
                actions.append(.buttonDown)
            }
            actions.append(.move(
                CGSize(width: location.x - start.x, height: location.y - start.y),
                interval: max(time - since, 1.0 / 120)))
            state = .moving(id: id, last: location, lastTime: time, dragging: afterTap)
            lastTapEnd = nil
            return actions
        case .moving(let id, let last, let lastTime, let dragging):
            guard let location = touches[id], location != last else { return [] }
            state = .moving(id: id, last: location, lastTime: time, dragging: dragging)
            return [.move(
                CGSize(width: location.x - last.x, height: location.y - last.y),
                interval: time - lastTime)]
        case .two(let two):
            return moveTwo(two, at: time)
        case .many(let many):
            return moveMany(many, at: time)
        }
    }

    public mutating func touchesEnded(_ ended: [Int], at time: TimeInterval) -> [TrackpadAction] {
        lift(ended, at: time, cancelled: false)
    }

    public mutating func touchesCancelled(_ cancelled: [Int], at time: TimeInterval) -> [TrackpadAction] {
        lift(cancelled, at: time, cancelled: true)
    }

    /// A still press held long enough becomes a drag.
    public mutating func tick(at time: TimeInterval) -> [TrackpadAction] {
        guard case .pressing(let id, _, let last, let since, _) = state,
              time - since >= tuning.holdDuration else { return [] }
        state = .moving(id: id, last: last, lastTime: time, dragging: true)
        lastTapEnd = nil
        return [.buttonDown]
    }

    /// Lets go of everything, when the surface stops getting touches.
    public mutating func reset() -> [TrackpadAction] {
        var actions: [TrackpadAction] = []
        switch state {
        case .moving(_, _, _, true):
            actions.append(.buttonUp)
        case .two(let two):
            actions += endTwo(two, cancelled: true, at: 0)
        case .many(let many):
            if let axis = many.axis {
                actions.append(.swipe(fingers: many.count, translation: .zero, phase: .cancelled, axis: axis))
            }
        default:
            break
        }
        state = .idle
        touches.removeAll()
        mostFingers = 0
        lastTapEnd = nil
        return actions
    }

    // MARK: Lifting

    private mutating func lift(_ ids: [Int], at time: TimeInterval, cancelled: Bool) -> [TrackpadAction] {
        let before = touches
        for id in ids {
            touches.removeValue(forKey: id)
        }
        var actions: [TrackpadAction] = []

        switch state {
        case .idle, .finishing:
            break
        case .pressing(let id, _, _, let since, let afterTap):
            guard touches[id] == nil else { break }
            if !cancelled, time - since <= tuning.tapDuration {
                actions.append(.click(.left))
                // The second tap of a double tap is a click like the first,
                // and does not start a third waiting for a drag.
                lastTapEnd = afterTap ? nil : (time, before[id] ?? .zero)
            }
            state = touches.isEmpty ? .idle : .finishing
        case .moving(let id, _, _, let dragging):
            guard touches[id] == nil else { break }
            if dragging {
                actions.append(.buttonUp)
            }
            state = touches.isEmpty ? .idle : .finishing
        case .two(let two):
            if !two.moved, two.kind == .undecided, !cancelled, mostFingers == 2 {
                // Both fingers up, short and still: a secondary click. Taken
                // on the first finger up, as a Mac takes it.
                if time - two.since <= tuning.tapDuration {
                    actions.append(.click(.right))
                }
            } else {
                actions += endTwo(two, cancelled: cancelled, at: time)
            }
            state = touches.isEmpty ? .idle : .finishing
        case .many(let many):
            if let axis = many.axis {
                let translation = along(displacement(many, before: before), axis)
                actions.append(.swipe(
                    fingers: many.count, translation: translation,
                    phase: cancelled ? .cancelled : .ended, axis: axis))
            } else if !cancelled, !many.moved, many.count == 3, time - many.since <= tuning.tapDuration {
                actions.append(.lookUp)
            }
            state = touches.isEmpty ? .idle : .finishing
        }
        if touches.isEmpty {
            mostFingers = 0
            if case .finishing = state { state = .idle }
        }
        return actions
    }

    // MARK: Two fingers

    private mutating func startMultiple(at time: TimeInterval) {
        lastTapEnd = nil
        let points = Array(touches.values)
        if touches.count == 2 {
            let ids = Array(touches.keys).sorted()
            let a = touches[ids[0]]!, b = touches[ids[1]]!
            let span = distance(a, b)
            let angle = atan2(b.y - a.y, b.x - a.x)
            let middle = centroid(of: [a, b])
            velocity.reset()
            velocity.record(middle, at: time)
            state = .two(TwoFingers(
                ids: ids, startCentroid: middle, startSpan: span, startAngle: angle,
                lastCentroid: middle, lastSpan: span, lastAngle: angle, since: time))
        } else {
            state = .many(ManyFingers(count: touches.count, startCentroid: centroid(of: points), since: time))
        }
    }

    private mutating func moveTwo(_ current: TwoFingers, at time: TimeInterval) -> [TrackpadAction] {
        var two = current
        guard let a = touches[two.ids[0]], let b = touches[two.ids[1]] else { return [] }
        let middle = centroid(of: [a, b])
        let span = distance(a, b)
        let angle = atan2(b.y - a.y, b.x - a.x)
        velocity.record(middle, at: time)
        var actions: [TrackpadAction] = []

        if two.kind == .undecided {
            let travel = distance(middle, two.startCentroid)
            let spread = abs(span - two.startSpan)
            let turn = abs(angleDifference(angle, two.startAngle)) * max(span, two.startSpan) / 2
            guard max(travel, spread, turn) > tuning.twoFingerDecision else {
                if max(travel, spread, turn) > tuning.tapSlop { two.moved = true }
                state = .two(two)
                return []
            }
            two.moved = true
            // Whichever the movement is mostly made of. A pinch with one
            // finger still carries the middle half as far as the fingers
            // spread, so spreading has to outdo travel, not match it.
            if spread > travel && spread >= turn {
                two.kind = .pinch
                actions.append(.magnify(0, phase: .began))
            } else if turn > travel && turn > spread {
                two.kind = .rotate
                actions.append(.rotate(0, phase: .began))
            } else {
                two.kind = .scroll
                // Starts from where the fingers were put down, so nothing of
                // the first movement is lost.
                actions.append(.scroll(.zero, phase: .began, releaseVelocity: .zero))
                actions.append(.scroll(
                    CGSize(width: middle.x - two.startCentroid.x, height: middle.y - two.startCentroid.y),
                    phase: .changed, releaseVelocity: .zero))
                two.lastCentroid = middle
                state = .two(two)
                return actions
            }
            // A pinch or a turn is measured from where it was decided.
            two.lastSpan = span
            two.lastAngle = angle
            two.lastCentroid = middle
            state = .two(two)
            return actions
        }

        switch two.kind {
        case .scroll:
            let delta = CGSize(width: middle.x - two.lastCentroid.x, height: middle.y - two.lastCentroid.y)
            if delta != .zero {
                actions.append(.scroll(delta, phase: .changed, releaseVelocity: .zero))
            }
        case .pinch:
            if two.lastSpan > 1, span > 1, span != two.lastSpan {
                actions.append(.magnify(span / two.lastSpan - 1, phase: .changed))
            }
        case .rotate:
            let degrees = -angleDifference(angle, two.lastAngle) * 180 / .pi
            if degrees != 0 {
                actions.append(.rotate(degrees, phase: .changed))
            }
        case .undecided:
            break
        }
        two.lastCentroid = middle
        two.lastSpan = span
        two.lastAngle = angle
        state = .two(two)
        return actions
    }

    private mutating func endTwo(_ two: TwoFingers, cancelled: Bool, at time: TimeInterval) -> [TrackpadAction] {
        let phase: TrackpadPhase = cancelled ? .cancelled : .ended
        switch two.kind {
        case .scroll:
            let release = cancelled ? .zero : velocity.velocity(at: time)
            return [.scroll(.zero, phase: phase, releaseVelocity: release)]
        case .pinch:
            return [.magnify(0, phase: phase)]
        case .rotate:
            return [.rotate(0, phase: phase)]
        case .undecided:
            return []
        }
    }

    // MARK: Three and more fingers

    private mutating func moveMany(_ current: ManyFingers, at time: TimeInterval) -> [TrackpadAction] {
        var many = current
        let translation = displacement(many, before: touches)
        if many.axis == nil {
            guard max(abs(translation.width), abs(translation.height)) > tuning.swipeDecision else {
                if max(abs(translation.width), abs(translation.height)) > tuning.tapSlop {
                    many.moved = true
                }
                state = .many(many)
                return []
            }
            many.moved = true
            let axis: TrackpadSwipeAxis = abs(translation.width) >= abs(translation.height)
                ? .horizontal : .vertical
            many.axis = axis
            state = .many(many)
            return [
                .swipe(fingers: many.count, translation: .zero, phase: .began, axis: axis),
                .swipe(fingers: many.count, translation: along(translation, axis), phase: .changed, axis: axis),
            ]
        }
        state = .many(many)
        return [.swipe(fingers: many.count, translation: along(translation, many.axis!), phase: .changed, axis: many.axis!)]
    }

    private func displacement(_ many: ManyFingers, before: [Int: CGPoint]) -> CGSize {
        let points = Array(before.values)
        guard !points.isEmpty else { return .zero }
        let middle = centroid(of: points)
        return CGSize(width: middle.x - many.startCentroid.x, height: middle.y - many.startCentroid.y)
    }

    private func along(_ translation: CGSize, _ axis: TrackpadSwipeAxis) -> CGSize {
        axis == .horizontal
            ? CGSize(width: translation.width, height: 0)
            : CGSize(width: 0, height: translation.height)
    }

    // MARK: Geometry

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private func centroid(of points: [CGPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }

    /// The smallest turn from `b` to `a`, in radians.
    private func angleDifference(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        var difference = a - b
        while difference > .pi { difference -= 2 * .pi }
        while difference < -.pi { difference += 2 * .pi }
        return difference
    }
}
