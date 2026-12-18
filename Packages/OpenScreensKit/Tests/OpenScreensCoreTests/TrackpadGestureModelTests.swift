import CoreGraphics
import Foundation
import Testing
@testable import OpenScreensCore

/// The trackpad deck has to answer fingers the way a Mac's own trackpad
/// does, and keep doing what a gesture started as. These drive the model
/// with touches the way UIKit reports them, at the times it would.
@Suite("Trackpad gestures")
struct TrackpadGestureModelTests {
    /// Fingers on a pad, moved in steps of a 120 Hz touch report.
    private struct Hand {
        var model = TrackpadGestureModel()
        var time: TimeInterval = 100
        var actions: [TrackpadAction] = []
        var fingers: [Int: CGPoint] = [:]

        mutating func down(_ points: [Int: CGPoint]) {
            for (id, point) in points { fingers[id] = point }
            actions += model.touchesBegan(points.map { TrackpadTouch(id: $0.key, location: $0.value) }, at: time)
        }

        /// Moves the given fingers by `delta` each, over `steps` reports.
        mutating func move(_ ids: [Int], by delta: CGVector, steps: Int = 10) {
            for _ in 0..<steps {
                time += 1.0 / 120
                var moved: [TrackpadTouch] = []
                for id in ids {
                    guard let point = fingers[id] else { continue }
                    let next = CGPoint(x: point.x + delta.dx / CGFloat(steps), y: point.y + delta.dy / CGFloat(steps))
                    fingers[id] = next
                    moved.append(TrackpadTouch(id: id, location: next))
                }
                actions += model.touchesMoved(moved, at: time)
            }
        }

        /// Moves each finger its own way, over `steps` reports.
        mutating func move(_ deltas: [Int: CGVector], steps: Int = 10) {
            for _ in 0..<steps {
                time += 1.0 / 120
                var moved: [TrackpadTouch] = []
                for (id, delta) in deltas {
                    guard let point = fingers[id] else { continue }
                    let next = CGPoint(x: point.x + delta.dx / CGFloat(steps), y: point.y + delta.dy / CGFloat(steps))
                    fingers[id] = next
                    moved.append(TrackpadTouch(id: id, location: next))
                }
                actions += model.touchesMoved(moved, at: time)
            }
        }

        mutating func up(_ ids: [Int]) {
            for id in ids { fingers.removeValue(forKey: id) }
            actions += model.touchesEnded(ids, at: time)
        }

        mutating func wait(_ seconds: TimeInterval) {
            time += seconds
            actions += model.tick(at: time)
        }

        mutating func take() -> [TrackpadAction] {
            defer { actions = [] }
            return actions
        }
    }

    private static let a = CGPoint(x: 100, y: 100)
    private static let b = CGPoint(x: 160, y: 100)
    private static let c = CGPoint(x: 220, y: 100)

    private func scrolled(_ actions: [TrackpadAction]) -> CGSize {
        actions.reduce(.zero) { total, action in
            guard case .scroll(let delta, _, _) = action else { return total }
            return CGSize(width: total.width + delta.width, height: total.height + delta.height)
        }
    }

    private func moved(_ actions: [TrackpadAction]) -> CGSize {
        actions.reduce(.zero) { total, action in
            guard case .move(let delta, _) = action else { return total }
            return CGSize(width: total.width + delta.width, height: total.height + delta.height)
        }
    }

    // MARK: One finger

    @Test func aTapClicks() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.time += 0.08
        hand.up([1])
        #expect(hand.take() == [.click(.left)])
    }

    @Test func aTapThatWandersALittleStillClicks() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.move([1], by: CGVector(dx: 4, dy: 3), steps: 3)
        hand.up([1])
        #expect(hand.take() == [.click(.left)])
    }

    @Test func twoTapsAreTwoClicks() {
        var hand = Hand()
        for _ in 0..<2 {
            hand.down([1: Self.a])
            hand.time += 0.07
            hand.up([1])
            hand.time += 0.1
        }
        #expect(hand.take() == [.click(.left), .click(.left)])
    }

    @Test func aFingerMovesThePointerFromWhereItWasPutDown() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.move([1], by: CGVector(dx: 60, dy: -30))
        hand.up([1])
        let actions = hand.take()
        #expect(!actions.contains(.click(.left)))
        let total = moved(actions)
        #expect(abs(total.width - 60) < 0.001 && abs(total.height + 30) < 0.001)
    }

    @Test func aTapAndAHalfDrags() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.time += 0.07
        hand.up([1])
        hand.time += 0.12
        hand.down([1: Self.a])
        hand.move([1], by: CGVector(dx: 80, dy: 0))
        hand.up([1])
        let actions = hand.take()
        #expect(actions.first == .click(.left))
        #expect(actions.filter { $0 == .buttonDown }.count == 1)
        #expect(actions.last == .buttonUp)
        #expect(abs(moved(actions).width - 80) < 0.001)
    }

    @Test func aPressHeldStillDrags() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.wait(0.2)
        #expect(hand.take().isEmpty)
        hand.wait(0.3)
        #expect(hand.take() == [.buttonDown])
        hand.move([1], by: CGVector(dx: 0, dy: 50))
        hand.up([1])
        let actions = hand.take()
        #expect(actions.last == .buttonUp)
        #expect(abs(moved(actions).height - 50) < 0.001)
    }

    // MARK: Two fingers

    @Test func twoFingersTappedAreASecondaryClick() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.time += 0.1
        hand.up([1])
        hand.up([2])
        #expect(hand.take() == [.click(.right)])
    }

    @Test func twoFingersPutDownOneAfterTheOtherAreStillASecondaryClick() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.time += 0.04
        hand.down([2: Self.b])
        hand.time += 0.08
        hand.up([1, 2])
        #expect(hand.take() == [.click(.right)])
    }

    @Test func twoFingersMovingTogetherScrollAndCoast() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.move([1, 2], by: CGVector(dx: 0, dy: -120), steps: 12)
        hand.up([1, 2])
        let actions = hand.take()
        guard case .scroll(_, .began, _) = actions.first else {
            Issue.record("no scroll began: \(actions)")
            return
        }
        #expect(abs(scrolled(actions).height + 120) < 0.001)
        guard case .scroll(_, .ended, let release) = actions.last else {
            Issue.record("no scroll ended: \(actions)")
            return
        }
        #expect(release.height < -1000, "fingers still moving when lifted coast")
    }

    /// No scroll keeps its fingers the same distance apart. One that drifts
    /// is still a scroll, all the way, and never zooms.
    @Test func aScrollThatDriftsApartStaysAScroll() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.move([1: CGVector(dx: 0, dy: -60), 2: CGVector(dx: 6, dy: -60)])
        hand.move([1: CGVector(dx: -10, dy: -60), 2: CGVector(dx: 14, dy: -60)])
        hand.up([1, 2])
        let actions = hand.take()
        #expect(!actions.contains { if case .magnify = $0 { true } else { false } })
        #expect(!actions.contains { if case .rotate = $0 { true } else { false } })
        #expect(scrolled(actions).height < -100)
    }

    @Test func fingersDrawnApartMagnify() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.move([1: CGVector(dx: -30, dy: 0), 2: CGVector(dx: 30, dy: 0)])
        hand.up([1, 2])
        let actions = hand.take()
        #expect(actions.first == .magnify(0, phase: .began))
        #expect(actions.last == .magnify(0, phase: .ended))
        let growth = actions.reduce(CGFloat(1)) { total, action in
            guard case .magnify(let delta, .changed) = action else { return total }
            return total * (1 + delta)
        }
        #expect(growth > 1.3, "the span grew from about 72 to 120 points")
        #expect(scrolled(actions) == .zero)
    }

    /// One finger held still and the other drawn away carries the middle
    /// of the two half as far as the span grows: that is a pinch.
    @Test func aPinchWithOneFingerStillMagnifies() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.move([2: CGVector(dx: 50, dy: 0)])
        hand.up([1, 2])
        let actions = hand.take()
        #expect(actions.first == .magnify(0, phase: .began))
    }

    @Test func fingersTurningRotate() {
        var hand = Hand()
        let center = CGPoint(x: 130, y: 100)
        hand.down([1: CGPoint(x: center.x - 40, y: center.y), 2: CGPoint(x: center.x + 40, y: center.y)])
        // A quarter turn, anticlockwise on the screen, in small steps.
        for step in 1...20 {
            let angle = CGFloat(step) / 20 * .pi / 2
            let one = CGPoint(x: center.x - 40 * cos(angle), y: center.y + 40 * sin(angle))
            let two = CGPoint(x: center.x + 40 * cos(angle), y: center.y - 40 * sin(angle))
            hand.move([1: CGVector(dx: one.x - hand.fingers[1]!.x, dy: one.y - hand.fingers[1]!.y),
                       2: CGVector(dx: two.x - hand.fingers[2]!.x, dy: two.y - hand.fingers[2]!.y)], steps: 1)
        }
        hand.up([1, 2])
        let actions = hand.take()
        #expect(actions.first == .rotate(0, phase: .began))
        let turned = actions.reduce(CGFloat(0)) { total, action in
            guard case .rotate(let degrees, .changed) = action else { return total }
            return total + degrees
        }
        #expect(turned > 60, "most of the quarter turn, anticlockwise: \(turned)")
    }

    /// The fingers of a scroll seldom lift together. The one left behind
    /// moves nothing and does not stop the content coasting.
    @Test func theLastFingerOfAScrollMovesNothing() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.move([1, 2], by: CGVector(dx: 0, dy: -100))
        hand.up([1])
        let ended = hand.take()
        guard case .scroll(_, .ended, _) = ended.last else {
            Issue.record("the scroll did not end with its first finger: \(ended)")
            return
        }
        hand.move([2], by: CGVector(dx: 40, dy: 30))
        hand.up([2])
        #expect(hand.take().isEmpty)
    }

    // MARK: Three fingers

    @Test func threeFingersTappedLookUp() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b, 3: Self.c])
        hand.time += 0.1
        hand.up([1, 2, 3])
        #expect(hand.take() == [.lookUp])
    }

    @Test func threeFingersSwipingUpFollowTheHand() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b, 3: Self.c])
        hand.move([1, 2, 3], by: CGVector(dx: 8, dy: -90))
        hand.up([1, 2, 3])
        let actions = hand.take()
        #expect(actions.first == .swipe(fingers: 3, translation: .zero, phase: .began, axis: .vertical))
        guard case .swipe(3, let translation, .ended, .vertical) = actions.last else {
            Issue.record("no swipe ended: \(actions)")
            return
        }
        #expect(abs(translation.height + 90) < 0.001 && translation.width == 0)
    }

    @Test func threeFingersPutDownOneAfterAnotherSwipeSideways() {
        var hand = Hand()
        hand.down([1: Self.a, 2: Self.b])
        hand.time += 0.03
        hand.down([3: Self.c])
        hand.move([1, 2, 3], by: CGVector(dx: -120, dy: 10))
        hand.up([1, 2, 3])
        let actions = hand.take()
        #expect(!actions.contains { if case .scroll = $0 { true } else { false } })
        #expect(actions.first == .swipe(fingers: 3, translation: .zero, phase: .began, axis: .horizontal))
    }

    @Test func resettingLetsGoOfADrag() {
        var hand = Hand()
        hand.down([1: Self.a])
        hand.wait(0.5)
        #expect(hand.take() == [.buttonDown])
        #expect(hand.model.isDragging)
        #expect(hand.model.reset() == [.buttonUp])
        #expect(!hand.model.isDragging)
    }
}
