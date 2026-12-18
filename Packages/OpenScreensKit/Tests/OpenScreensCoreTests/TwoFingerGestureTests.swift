import CoreGraphics
import Testing
@testable import OpenScreensCore

@Suite("Two fingers on a trackpad")
struct TwoFingerGestureTests {

    /// The zoom steps given as two fingers spread through `scales`.
    private func steps(_ fingers: inout TwoFingerGesture, _ scales: [CGFloat]) -> [Int] {
        scales.map { fingers.spread(to: $0) }
    }

    /// A long scroll never keeps its fingers the same distance apart. The
    /// laptop deck's trackpad used to take a scroll whose fingers had drifted
    /// an eighth apart for a pinch: it stopped scrolling and, a little
    /// further on, typed ⌘= into the Mac.
    @Test func aScrollWhoseFingersDriftApartStaysAScroll() {
        var fingers = TwoFingerGesture()
        let isScroll = fingers.panBegan()
        #expect(isScroll)
        let drift = stride(from: 1.0, through: 1.8, by: 0.05).map { CGFloat($0) }
        let given = steps(&fingers, drift)
        #expect(given.allSatisfy { $0 == 0 })
        #expect(fingers.kind == .scroll)
    }

    @Test func fingersDrawnApartBeforeTheyMoveArePinchingAndZoomInAStepAtATime() {
        var fingers = TwoFingerGesture()
        let first = fingers.spread(to: 1.05)
        #expect(first == 0)
        #expect(fingers.kind == .undecided)
        // Past the threshold it is a pinch, but not yet a step of zoom; then
        // a step, nothing while held there, another step, and brought back
        // together past where it started, three steps out.
        let given = steps(&fingers, [1.15, 1.3, 1.3, 1.6, 0.7])
        #expect(given == [0, 1, 0, 1, -3])
        #expect(fingers.kind == .pinch)
        // The fingers moving across the pad now do not make it a scroll.
        let isScroll = fingers.panBegan()
        #expect(!isScroll)
    }

    @Test func fingersDrawnTogetherZoomOut() {
        var fingers = TwoFingerGesture()
        let given = steps(&fingers, [0.85, 0.75])
        #expect(given == [0, -1])
        #expect(fingers.kind == .pinch)
    }

    @Test func liftingTheFingersDecidesTheNextOnesAfresh() {
        var fingers = TwoFingerGesture()
        _ = fingers.panBegan()
        fingers.end()
        #expect(fingers.kind == .undecided)
        let given = steps(&fingers, [1.3])
        #expect(given == [1])
        #expect(fingers.kind == .pinch)
    }

    @Test func aScaleThatIsNoNumberIsIgnored() {
        var fingers = TwoFingerGesture()
        let given = steps(&fingers, [0, .nan, .infinity])
        #expect(given == [0, 0, 0])
        #expect(fingers.kind == .undecided)
    }
}
