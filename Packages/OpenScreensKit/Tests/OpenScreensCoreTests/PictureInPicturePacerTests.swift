import Foundation
import Testing
@testable import OpenScreensCore

/// When the Picture in Picture window is given a picture, and how often.
@Suite("When the Picture in Picture window draws")
struct PictureInPicturePacerTests {

    /// Offers the pictures numbered by their place in `times` as the session
    /// shows them, and gives the window the picture waiting whenever its turn
    /// comes, as the app's timer does, then lets the screen go still.
    /// Returns when the window was given each picture, and which.
    private func run(
        _ pacer: inout PictureInPicturePacer<Int>, offering times: [TimeInterval]
    ) -> [(time: TimeInterval, picture: Int)] {
        var shown: [(time: TimeInterval, picture: Int)] = []
        func takeWaiting(before time: TimeInterval) {
            while let due = pacer.dueTime, due <= time, let picture = pacer.take(at: due) {
                shown.append((due, picture))
            }
        }
        for (picture, time) in times.enumerated() {
            takeWaiting(before: time)
            if let given = pacer.offer(picture, at: time) {
                shown.append((time, given))
            }
        }
        takeWaiting(before: .infinity)
        return shown
    }

    @Test func atFifteenFramesASecondTheWindowIsGivenNoMoreThanThat() {
        var pacer = PictureInPicturePacer<Int>(interval: 1.0 / 15)
        // A session showing sixty pictures a second for two seconds.
        let shown = run(&pacer, offering: (0..<120).map { Double($0) / 60 })
        let gaps = zip(shown.dropFirst(), shown).map { $0.time - $1.time }
        #expect(gaps.allSatisfy { $0 >= 1.0 / 15 - 1e-9 }, "\(gaps)")
        #expect((29...31).contains(shown.count), "\(shown.count)")
        #expect(shown.last?.picture == 119)
    }

    @Test func atThirtyFramesASecondTheWindowIsGivenNoMoreThanThat() {
        var pacer = PictureInPicturePacer<Int>(interval: 1.0 / 30)
        // A screen here that shows a hundred and twenty a second.
        let shown = run(&pacer, offering: (0..<240).map { Double($0) / 120 })
        let gaps = zip(shown.dropFirst(), shown).map { $0.time - $1.time }
        #expect(gaps.allSatisfy { $0 >= 1.0 / 30 - 1e-9 }, "\(gaps)")
        #expect((59...61).contains(shown.count), "\(shown.count)")
        #expect(shown.last?.picture == 239)
    }

    @Test func atTheFullRateEveryPictureGoesThroughAsItComes() {
        var pacer = PictureInPicturePacer<Int>(interval: 0)
        let times = (0..<60).map { Double($0) / 120 }
        let shown = run(&pacer, offering: times)
        #expect(shown.map(\.picture) == Array(0..<60))
        #expect(shown.map(\.time) == times)
    }

    /// The window can miss nothing that the session showed last: the change
    /// just before the remote screen goes still is shown, one turn later at
    /// most.
    @Test func theChangeJustBeforeTheScreenGoesStillIsShown() throws {
        var pacer = PictureInPicturePacer<Int>(interval: 1.0 / 15)
        #expect(pacer.offer(1, at: 10) == 1)
        #expect(pacer.offer(2, at: 10.004) == nil)

        let due = try #require(pacer.dueTime)
        #expect(abs(due - (10 + 1.0 / 15)) < 1e-9)
        #expect(pacer.take(at: due - 0.01) == nil, "Not before its turn")
        #expect(pacer.take(at: due) == 2)
        #expect(pacer.dueTime == nil)
    }

    @Test func aPictureWaitingGivesWayToTheOneAfterIt() {
        var pacer = PictureInPicturePacer<Int>(interval: 0.5)
        _ = pacer.offer(1, at: 0)
        #expect(pacer.offer(2, at: 0.1) == nil)
        #expect(pacer.offer(3, at: 0.2) == nil)
        #expect(pacer.take(at: 0.5) == 3)
        #expect(pacer.take(at: 1) == nil)
    }

    @Test func aStillScreenGivesTheWindowNothingMore() {
        var pacer = PictureInPicturePacer<Int>(interval: 1.0 / 30)
        #expect(pacer.offer(1, at: 0) == 1)
        #expect(pacer.dueTime == nil)
        #expect(pacer.take(at: 60) == nil)
    }

    @Test func aPictureAfterAQuietSpellIsShownAtOnce() {
        var pacer = PictureInPicturePacer<Int>(interval: 1.0 / 15)
        _ = pacer.offer(1, at: 0)
        #expect(pacer.offer(2, at: 5) == 2)
    }

    /// While the window may come up by itself it is kept a picture to open
    /// on, a second behind the session at most.
    @Test func waitingToComeUpByItselfTheWindowIsGivenAPictureASecond() {
        var pacer = PictureInPicturePacer<Int>(interval: 1)
        // Five seconds of a screen that keeps changing.
        let shown = run(&pacer, offering: (0..<300).map { Double($0) / 60 })
        #expect((5...6).contains(shown.count), "\(shown.count)")
        #expect(shown.last?.picture == 299)
    }

    @Test func aPictureWaitingIsDueSoonerOnceTheWindowIsUp() throws {
        var pacer = PictureInPicturePacer<Int>(interval: 1)
        _ = pacer.offer(1, at: 0)
        _ = pacer.offer(2, at: 0.1)
        #expect(pacer.dueTime == 1)

        pacer.interval = 1.0 / 30
        let due = try #require(pacer.dueTime)
        #expect(abs(due - 1.0 / 30) < 1e-9)
        #expect(pacer.take(at: 0.1) == 2)
    }

    @Test func closingTheWindowForgetsThePictureWaiting() {
        var pacer = PictureInPicturePacer<Int>(interval: 1.0 / 15)
        _ = pacer.offer(1, at: 0)
        _ = pacer.offer(2, at: 0.01)

        pacer.reset()

        #expect(pacer.dueTime == nil)
        #expect(pacer.take(at: 1) == nil)
        #expect(pacer.offer(3, at: 0.02) == 3, "The next one goes through at once")
    }
}
