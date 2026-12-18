import CoreGraphics
import Foundation
import Testing
@testable import OpenScreensCore

@Suite("Device posture")
struct DevicePostureTests {

    @Test func aDeviceWithNothingToReportIsOpen() {
        #expect(DevicePosture.resolve(hingeIsClosed: false, hingeIsLaptopLike: false) == .open)
    }

    @Test func aHingeHeldLikeALaptopDecidesEvenAgainstBeingShut() {
        // The two are never both true in a real reading, but the answer must
        // not depend on which way a caller got there: half open is the
        // posture with something to do about the screen, so it wins.
        #expect(DevicePosture.resolve(hingeIsClosed: true, hingeIsLaptopLike: true) == .halfOpen)
        #expect(DevicePosture.resolve(hingeIsClosed: false, hingeIsLaptopLike: true) == .halfOpen)
    }

    @Test func aShutHingeIsFolded() {
        #expect(DevicePosture.resolve(hingeIsClosed: true, hingeIsLaptopLike: false) == .folded)
    }

    @Test func everyPostureIsNamedForASettingsScreen() {
        // Title case, because these are the words of a control.
        #expect(DevicePosture.allCases.map(\.title) == ["Folded", "Half Open", "Open"])
    }

    @Test func aPostureThisVersionDoesNotKnowIsReadAsOpen() throws {
        let decoded = try JSONDecoder().decode(
            [DevicePosture].self, from: Data(#"["tent","folded"]"#.utf8))
        #expect(decoded == [.open, .folded])
    }
}

