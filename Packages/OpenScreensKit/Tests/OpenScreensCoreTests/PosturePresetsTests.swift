import CoreGraphics
import Foundation
import Testing
@testable import OpenScreensCore

@Suite("Posture presets")
struct PosturePresetsTests {

    @Test func nothingChosenChangesNothing() {
        let settings = ConnectionSettings(moreSpace: true, touchInput: .trackpad)
        for posture in DevicePosture.allCases {
            #expect(settings.overlaid(for: posture) == settings)
        }
        #expect(PosturePresets().isEmpty)
    }

    @Test func aPostureSaysOnlyWhatItHasAnOpinionAbout() {
        var settings = ConnectionSettings(moreSpace: true, touchInput: .trackpad)
        settings.postures.folded = PosturePresets.Preset(touchInput: .touch)
        let folded = settings.overlaid(for: .folded)
        #expect(folded.touchInput == .touch)
        // The desktop size was not mentioned, so it stays as it was set.
        #expect(folded.moreSpace == true)
        // And the other postures are untouched by this one.
        #expect(settings.overlaid(for: .open).touchInput == .trackpad)
    }

    @Test func theBaselineIsWhatGetsSavedNotWhatIsInForce() {
        // Unfolding must not leave the folded phone's answers behind as
        // though someone had typed them in.
        var settings = ConnectionSettings(touchInput: .trackpad)
        settings.postures.folded = PosturePresets.Preset(touchInput: .touch, moreSpace: true)
        let folded = settings.overlaid(for: .folded)
        #expect(folded.touchInput == .touch)
        #expect(settings.touchInput == .trackpad)
        #expect(settings.postures.folded.touchInput == .touch)
    }

    /// A change made while the phone is held a way is kept where the
    /// setting in force came from: the posture's answer when it has one,
    /// which would otherwise go on overruling the change.
    @Test func aChangeIsKeptWhereTheSettingInForceCameFrom() {
        var computer = ConnectionSettings(scaling: .fit, touchInput: .trackpad)
        computer.postures.folded = PosturePresets.Preset(touchInput: .touch)

        var inForce = computer.overlaid(for: .folded)
        #expect(inForce.touchInput == .touch)
        // Touch Mode switched in the session, and the picture filled.
        inForce.touchInput = .trackpad
        inForce.scaling = .fill
        let kept = computer.keeping(inForce, madeWhileHeld: .folded)

        #expect(kept.postures.folded.touchInput == .trackpad)
        #expect(kept.overlaid(for: .folded).touchInput == .trackpad)
        // Folded has no answer for scaling: that is the computer's own.
        #expect(kept.scaling == .fill)
        #expect(kept.postures.folded.isEmpty == false)
        #expect(kept.postures.open.isEmpty)
    }

    @Test func aChangeToWhatThePostureLeavesAloneIsTheComputersOwn() {
        var computer = ConnectionSettings(moreSpace: false, touchInput: .trackpad)
        computer.postures.folded = PosturePresets.Preset(touchInput: .touch)

        var inForce = computer.overlaid(for: .folded)
        inForce.moreSpace = true
        let kept = computer.keeping(inForce, madeWhileHeld: .folded)

        #expect(kept.moreSpace)
        #expect(kept.postures.folded.moreSpace == nil)
        // And the folded phone's touch mode is not copied into the
        // computer's own.
        #expect(kept.touchInput == .trackpad)
        #expect(kept.postures.folded.touchInput == .touch)
    }

    @Test func withoutAPostureAChangeIsTheComputersOwn() {
        var computer = ConnectionSettings(touchInput: .trackpad)
        computer.postures.open = PosturePresets.Preset(touchInput: .trackpad)
        var edited = computer
        edited.touchInput = .touch
        #expect(computer.keeping(edited, madeWhileHeld: nil) == edited)
    }

    @Test func theDeckIsNotASettingAndStaysWhereItWasPut() {
        var settings = ConnectionSettings(touchInput: .trackpad)
        settings.postures.halfOpen = PosturePresets.Preset(showsDeck: true)
        // A posture whose only opinion is about the deck changes no setting.
        #expect(settings.overlaid(for: .halfOpen) == settings)
        #expect(settings.postures.halfOpen.showsDeck == true)
    }

    @Test func theDefaultsForAFoldingPhoneAnswerEveryPosture() {
        let presets = PosturePresets.foldableDefaults
        #expect(!presets.isEmpty)
        #expect(presets[.folded].touchInput == .touch)
        #expect(presets[.folded].moreSpace == false)
        #expect(presets[.folded].showsDeck == false)
        #expect(presets[.open].touchInput == .trackpad)
        #expect(presets[.open].moreSpace == true)
        #expect(presets[.halfOpen].touchInput == nil)
        #expect(presets[.halfOpen].showsDeck == true)
    }

    @Test func aPartialRecordIsReadWithTheRestLeftAlone() throws {
        // A library written by a version that had fewer postures, or by hand.
        let decoded = try JSONDecoder().decode(
            PosturePresets.self, from: Data(#"{"folded":{"touchInput":"touch"}}"#.utf8))
        #expect(decoded.folded.touchInput == .touch)
        #expect(decoded.folded.moreSpace == nil)
        #expect(decoded.halfOpen.isEmpty)
        #expect(decoded.open.isEmpty)
    }

    /// A touch mode written by a newer version is no answer, where it used
    /// to be read as an answer of Trackpad that nobody had given.
    @Test func aTouchModeThisVersionDoesNotKnowIsNoAnswer() throws {
        let decoded = try JSONDecoder().decode(
            [PosturePresets.Preset].self,
            from: Data(#"[{"touchInput":"palmGestures","moreSpace":true},{"touchInput":"touch"},{}]"#.utf8))
        #expect(decoded[0].touchInput == nil)
        #expect(decoded[0].moreSpace == true)
        #expect(decoded[1].touchInput == .touch)
        #expect(decoded[2].isEmpty)
    }

    @Test func settingsCarryTheirPosturesThroughADocument() throws {
        var settings = ConnectionSettings(quality: .standard)
        settings.postures = .foldableDefaults
        let decoded = try JSONDecoder().decode(
            ConnectionSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
    }

    @Test func settingsFromBeforeThereWerePosturesStillLoad() throws {
        let old = Data(#"{"quality":"highPerformance","resolution":"matchWindow"}"#.utf8)
        let decoded = try JSONDecoder().decode(ConnectionSettings.self, from: old)
        #expect(decoded.postures.isEmpty)
    }
}
