import XCTest
@testable import RFBRendering

/// Pictures are shown at the pace the Mac took them, however unevenly they
/// arrive: these tests give the clock arrivals of known shapes and check
/// the times it gives back.
final class VideoPlayoutClockTests: XCTestCase {
    /// 60 pictures a second on Apple's 24 kHz video clock.
    private static let ticksPerPicture: UInt32 = 400
    private static let nanosPerPicture: Double = 1_000_000_000.0 / 60

    /// The time picture `index` was taken, plus how long the trip took, on
    /// a host clock that started long ago.
    private static func ready(_ index: Int, late: Double) -> UInt64 {
        UInt64(5_000_000_000 + Double(index) * nanosPerPicture + late)
    }

    /// A small, repeatable spread of lateness.
    private struct Lateness {
        private var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        mutating func next(upTo maximum: Double) -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53) * maximum
        }
    }

    func testPicturesArrivingEvenlyAreShownAtOnceAndEvenly() {
        var clock = VideoPlayoutClock()
        var times: [UInt64] = []
        for index in 0..<120 {
            let ready = Self.ready(index, late: 4_000_000)
            let time = clock.presentationTime(
                rtpTimestamp: UInt32(1000) &+ UInt32(index) * Self.ticksPerPicture,
                readyNanos: ready)
            XCTAssertGreaterThanOrEqual(time, ready)
            XCTAssertLessThanOrEqual(time, ready + 2_000_001, "no more than the margin is added")
            times.append(time)
        }
        assertEvenlySpaced(times.suffix(100))
    }

    func testPicturesArrivingUnevenlyAreShownEvenly() {
        var clock = VideoPlayoutClock()
        var lateness = Lateness()
        var times: [UInt64] = []
        var shownBeforeReady = 0
        for index in 0..<600 {
            let ready = Self.ready(index, late: 3_000_000 + lateness.next(upTo: 10_000_000))
            let time = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture,
                readyNanos: ready)
            if index >= 120 {
                times.append(time)
                if time < ready { shownBeforeReady += 1 }
            }
        }
        // All but a few are in time, and all keep the pace they were taken
        // at: the delay moves seldom, and by less than a refresh of a
        // 120 Hz display when it does.
        XCTAssertLessThan(shownBeforeReady, times.count * 4 / 100)
        assertEvenlySpaced(times, accuracy: 1_500_000)
        let moved = zip(times, times.dropFirst()).filter {
            abs(Double($1) - Double($0) - Self.nanosPerPicture) > 150_000
        }
        XCTAssertLessThan(moved.count, times.count / 50)
        XCTAssertLessThanOrEqual(clock.currentDelayNanos, 13_000_000)
    }

    /// A VPN or a Wi-Fi network handing packets over in batches: here every
    /// 10 ms, which is not a multiple of a picture's 16.7.
    func testPicturesArrivingInBatchesAreShownEvenly() {
        var clock = VideoPlayoutClock()
        var times: [UInt64] = []
        var late = 0
        for index in 0..<600 {
            let taken = Self.ready(index, late: 2_000_000)
            let batch: UInt64 = 10_000_000
            let ready = (taken / batch + 1) * batch
            let time = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture,
                readyNanos: ready)
            if index >= 120 {
                times.append(time)
                if time < ready { late += 1 }
            }
        }
        XCTAssertEqual(late, 0)
        assertEvenlySpaced(times)
    }

    func testPicturesLaterThanTheLargestDelayAreShownAtOnce() {
        var clock = VideoPlayoutClock(configuration: .init(maximumDelayNanos: 20_000_000))
        for index in 0..<120 {
            _ = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture,
                readyNanos: Self.ready(index, late: 0))
        }
        // One picture very late: it is not waited for, and does not move the
        // pictures after it more than the largest delay.
        let lateReady = Self.ready(120, late: 80_000_000)
        let lateTime = clock.presentationTime(
            rtpTimestamp: 120 * Self.ticksPerPicture, readyNanos: lateReady)
        XCTAssertLessThan(lateTime, lateReady)
        XCTAssertLessThanOrEqual(clock.currentDelayNanos, 20_000_000)
    }

    func testTheDelayComesDownOnceTheNetworkHasStayedCalm() {
        var clock = VideoPlayoutClock()
        var lateness = Lateness()
        var index = 0
        for _ in 0..<240 {
            _ = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture,
                readyNanos: Self.ready(index, late: lateness.next(upTo: 12_000_000)))
            index += 1
        }
        let jittery = clock.currentDelayNanos
        XCTAssertGreaterThan(jittery, 8_000_000)
        var previous: UInt64?
        var steps = 0
        for picture in 0..<600 {
            let time = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture,
                readyNanos: Self.ready(index, late: 0))
            if let previous, abs(Double(time) - Double(previous) - Self.nanosPerPicture) > 1_000 {
                steps += 1
                // Not while the last of the lateness is still in the window,
                // nor before the calm has lasted.
                XCTAssertGreaterThan(picture, 120 + 60)
            }
            previous = time
            index += 1
        }
        // It came down, and in one step rather than a picture at a time.
        XCTAssertLessThanOrEqual(steps, 2)
        XCTAssertLessThanOrEqual(clock.currentDelayNanos, 2_000_001)
    }

    /// Pictures that keep arriving a few milliseconds apart in lateness,
    /// as they do from a Mac to itself, are given one delay that does not
    /// move: each change would move them across a refresh.
    func testTheDelayHoldsStillWhilePicturesKeepTheirUsualLateness() {
        var clock = VideoPlayoutClock()
        var lateness = Lateness()
        var previous: UInt64?
        var moves = 0
        for index in 0..<1500 {
            let ready = Self.ready(index, late: 8_000_000 + lateness.next(upTo: 9_000_000))
            let time = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture, readyNanos: ready)
            if index >= 240, let previous,
               abs(Double(time) - Double(previous) - Self.nanosPerPicture) > 1_000 {
                moves += 1
            }
            previous = time
        }
        XCTAssertLessThanOrEqual(moves, 2, "the delay moved \(moves) times in 21 seconds")
    }

    func testTimestampsThatWrapAroundKeepThePace() {
        var clock = VideoPlayoutClock()
        var times: [UInt64] = []
        let start = UInt32.max - 30 * Self.ticksPerPicture
        for index in 0..<90 {
            times.append(clock.presentationTime(
                rtpTimestamp: start &+ UInt32(index) * Self.ticksPerPicture,
                readyNanos: Self.ready(index, late: 1_000_000)))
        }
        assertEvenlySpaced(times.suffix(80))
    }

    func testANewStreamStartsTheClockAgain() {
        var clock = VideoPlayoutClock()
        for index in 0..<60 {
            _ = clock.presentationTime(
                rtpTimestamp: UInt32(index) * Self.ticksPerPicture,
                readyNanos: Self.ready(index, late: 0))
        }
        // A timestamp a day away: a new stream, not a picture to wait a day for.
        let ready = Self.ready(61, late: 0)
        let time = clock.presentationTime(rtpTimestamp: 2_000_000_000, readyNanos: ready)
        XCTAssertGreaterThanOrEqual(time, ready)
        XCTAssertLessThanOrEqual(time, ready + 2_000_001)
    }

    private func assertEvenlySpaced<S: Sequence>(
        _ times: S, accuracy: Double = 150_000, file: StaticString = #filePath, line: UInt = #line
    ) where S.Element == UInt64 {
        let values = Array(times)
        for (earlier, later) in zip(values, values.dropFirst()) {
            let gap = Double(later) - Double(earlier)
            XCTAssertEqual(gap, Self.nanosPerPicture, accuracy: accuracy, file: file, line: line)
        }
    }
}
