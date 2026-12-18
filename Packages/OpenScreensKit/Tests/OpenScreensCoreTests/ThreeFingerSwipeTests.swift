import CoreGraphics
import Foundation
import Testing
@testable import OpenScreensCore

@Suite("Swipe direction")
struct SwipeDirectionTests {

    @Test func aFlickUpTheScreenIsUp() {
        // A view's own coordinates, where going up the screen is negative.
        #expect(SwipeDirection.resolve(translation: CGPoint(x: 4, y: -120)) == .up)
        #expect(SwipeDirection.resolve(translation: CGPoint(x: -4, y: 120)) == .down)
        #expect(SwipeDirection.resolve(translation: CGPoint(x: 120, y: 4)) == .right)
        #expect(SwipeDirection.resolve(translation: CGPoint(x: -120, y: -4)) == .left)
    }

    @Test func aMovementTooShortToHaveMeantAnythingIsNotASwipe() {
        #expect(SwipeDirection.resolve(translation: CGPoint(x: 0, y: -30)) == nil)
        #expect(SwipeDirection.resolve(translation: .zero) == nil)
    }

    @Test func aMovementNearTheDiagonalIsNotASwipeEither() {
        // Three fingers that went up and to the side said neither.
        #expect(SwipeDirection.resolve(translation: CGPoint(x: -90, y: -90)) == nil)
        #expect(SwipeDirection.resolve(translation: CGPoint(x: 70, y: -100)) == nil)
        // Past the ratio, and the longer way decides.
        #expect(SwipeDirection.resolve(translation: CGPoint(x: 60, y: -100)) == .up)
    }

    @Test func theRatioCanBeAskedFor() {
        let translation = CGPoint(x: 70, y: -100)
        #expect(SwipeDirection.resolve(translation: translation) == nil)
        #expect(SwipeDirection.resolve(translation: translation, straightness: 1.2) == .up)
    }
}

@Suite("Three-finger swipes")
struct ThreeFingerSwipeTests {

    @Test func movingThePictureSendsNothingToTheComputer() {
        for swipe in SwipeDirection.allCases {
            #expect(ThreeFingerSwipeAction.panPicture.shortcut(for: swipe, on: .mac) == nil)
        }
    }

    /// The four answers are the Mac's own defaults, and they are the same
    /// shortcuts the shortcut list already offers, so a swipe and a tap on
    /// the button for Mission Control cannot do two different things.
    ///
    /// The keys are checked as well as the name: the names are in the
    /// user's language, and finding a shortcut by its English name found
    /// none in Chinese.
    @Test(arguments: [
        (SwipeDirection.up, "Mission Control", RemoteKey.special(.up)),
        (.down, "App Exposé", .special(.down)),
        (.left, "Next Space", .special(.right)),
        (.right, "Previous Space", .special(.left)),
    ])
    func aSwipeDoesWhatThreeFingersDoOnATrackpad(swipe: SwipeDirection, name: String, key: RemoteKey) {
        let shortcut = ThreeFingerSwipeAction.macGestures.shortcut(for: swipe, on: .mac)
        #expect(shortcut?.name == name)
        #expect(shortcut?.key == key)
        #expect(shortcut?.modifiers == [.control])
        #expect(RemoteShortcut.builtIn(for: .mac).contains(where: { $0.id == shortcut?.id }))
    }

    @Test func aSwipeSendsNothingToAComputerThatIsNotAMac() {
        // What these keys mean somewhere else is not something to guess at.
        for kind in [ComputerKind.windows, .linux, .raspberryPi, .other] {
            #expect(ThreeFingerSwipeAction.macGestures.shortcut(for: .up, on: kind) == nil)
        }
    }

    @Test func anActionThisVersionDoesNotKnowStillMovesThePicture() throws {
        let decoded = try JSONDecoder().decode(
            [ThreeFingerSwipeAction].self,
            from: Data(#"["fourFingerPointers","macGestures"]"#.utf8))
        #expect(decoded == [.panPicture, .macGestures])
    }

    @Test func settingsFromBeforeThereWereSwipesStillMoveThePicture() throws {
        let old = Data(#"{"quality":"highPerformance","resolution":"matchWindow"}"#.utf8)
        let decoded = try JSONDecoder().decode(ConnectionSettings.self, from: old)
        #expect(decoded.threeFingerSwipes == .panPicture)
    }

    @Test func theChoiceIsKeptWithTheComputer() throws {
        var settings = ConnectionSettings()
        settings.threeFingerSwipes = .macGestures
        let decoded = try JSONDecoder().decode(
            ConnectionSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
    }
}
