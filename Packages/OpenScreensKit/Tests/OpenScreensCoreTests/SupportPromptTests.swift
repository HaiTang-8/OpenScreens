import Foundation
import Testing
@testable import OpenScreensCore

/// When the app asks for a star by itself, and when it has asked enough.
@Suite struct SupportPromptTests {
    private typealias Rule = SupportPrompt.Rule

    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let useful = SupportPrompt.Rule.usefulSessionLength
    private let day: TimeInterval = 24 * 60 * 60

    /// A prompt that has seen `count` useful sessions, the first at `start`
    /// and the others an hour apart.
    private func prompt(after count: Int) -> SupportPrompt {
        var prompt = SupportPrompt()
        for index in 0..<count {
            prompt.sessionUsed(connectedFor: useful, at: start + Double(index) * 3600)
        }
        return prompt
    }

    @Test func nobodyIsAskedAtTheStart() {
        let prompt = SupportPrompt()
        #expect(!prompt.isAsking)
        #expect(prompt.asksByItself)
        #expect(prompt.usefulSessions == 0)
    }

    @Test func aLookIsNotAUse() {
        var prompt = SupportPrompt()
        for index in 0..<20 {
            prompt.sessionUsed(connectedFor: useful - 1, at: start + Double(index) * day)
        }
        #expect(prompt.usefulSessions == 0)
        #expect(!prompt.isAsking)
    }

    /// A session is counted once, and whoever counts it has to know
    /// whether it was: one that was too short when the app was left may
    /// count when it is closed.
    @Test func itSaysWhetherASessionWasCounted() {
        var prompt = SupportPrompt()
        let aLook = prompt.sessionUsed(connectedFor: useful - 1, at: start)
        #expect(!aLook)
        let aUse = prompt.sessionUsed(connectedFor: useful, at: start)
        #expect(aUse)
        #expect(prompt.usefulSessions == 1)

        // Not while the question is on show, and not once it has been
        // answered for good.
        prompt = self.prompt(after: Rule.sessionsBeforeAsking - 1)
        let theOneThatAsks = prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        #expect(theOneThatAsks)
        #expect(prompt.isAsking)
        let whileAsking = prompt.sessionUsed(connectedFor: useful, at: start + 3 * day)
        #expect(!whileAsking)
        prompt.followStarLink(at: start + 4 * day)
        let afterTheAnswer = prompt.sessionUsed(connectedFor: useful, at: start + 5 * day)
        #expect(!afterTheAnswer)
        #expect(prompt.usefulSessions == Rule.sessionsBeforeAsking)
    }

    @Test func nobodyIsAskedInTheirFirstSitting() {
        // More sessions than the rule wants, all on the first day.
        let prompt = prompt(after: Rule.sessionsBeforeAsking + 3)
        #expect(prompt.usefulSessions == Rule.sessionsBeforeAsking + 3)
        #expect(!prompt.isAsking)
    }

    @Test func aDayLaterIsTooSoonWithoutEnoughSessions() {
        var prompt = prompt(after: 1)
        prompt.sessionUsed(connectedFor: useful, at: start + 5 * day)
        #expect(prompt.usefulSessions == 2)
        #expect(!prompt.isAsking)
    }

    @Test func theQuestionComesAfterAFewSessionsAndADay() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking - 1)
        prompt.sessionUsed(connectedFor: useful, at: start + Rule.timeBeforeAsking - 1)
        #expect(!prompt.isAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + Rule.timeBeforeAsking)
        #expect(prompt.isAsking)
    }

    @Test func theQuestionStaysUntilItIsAnswered() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        #expect(prompt.isAsking)
        let asked = prompt
        // More sessions change nothing while it is on show.
        prompt.sessionUsed(connectedFor: useful, at: start + 3 * day)
        prompt.sessionUsed(connectedFor: useful, at: start + 90 * day)
        #expect(prompt == asked)
    }

    @Test func notNowIsAskedAboutOnceMoreAndMuchLater() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        let declined = start + 2 * day + 60
        prompt.decline(at: declined)
        #expect(!prompt.isAsking)
        #expect(prompt.timesDeclined == 1)
        #expect(prompt.asksByItself)

        // Enough sessions, but not enough time since the answer.
        for index in 0..<(Rule.sessionsBeforeAskingAgain + 2) {
            prompt.sessionUsed(connectedFor: useful, at: declined + Double(index + 1) * day)
        }
        #expect(!prompt.isAsking)

        // Enough of both.
        prompt.sessionUsed(connectedFor: useful, at: declined + Rule.timeBeforeAskingAgain)
        #expect(prompt.isAsking)
    }

    @Test func enoughTimeIsNotEnoughWithoutTheSessions() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        let declined = start + 2 * day + 60
        prompt.decline(at: declined)
        for index in 0..<(Rule.sessionsBeforeAskingAgain - 1) {
            prompt.sessionUsed(
                connectedFor: useful, at: declined + Rule.timeBeforeAskingAgain + Double(index) * day)
        }
        #expect(!prompt.isAsking)
        prompt.sessionUsed(connectedFor: useful, at: declined + Rule.timeBeforeAskingAgain + 30 * day)
        #expect(prompt.isAsking)
    }

    @Test func afterTheSecondNotNowTheAppNeverAsksAgain() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        var now = start + 2 * day + 60
        prompt.decline(at: now)
        for _ in 0..<Rule.sessionsBeforeAskingAgain {
            now += Rule.timeBeforeAskingAgain
            prompt.sessionUsed(connectedFor: useful, at: now)
        }
        #expect(prompt.isAsking)
        prompt.decline(at: now)

        #expect(prompt.timesDeclined == Rule.timesAsked)
        #expect(!prompt.asksByItself)
        let settled = prompt
        for _ in 0..<200 {
            now += Rule.timeBeforeAskingAgain
            prompt.sessionUsed(connectedFor: 3600, at: now)
        }
        #expect(prompt == settled)
        #expect(!prompt.isAsking)
    }

    @Test func followingTheLinkAnswersTheQuestionForGood() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        #expect(prompt.isAsking)
        prompt.followStarLink(at: start + 2 * day + 30)
        #expect(!prompt.isAsking)
        #expect(prompt.starLinkFollowed == start + 2 * day + 30)
        #expect(!prompt.asksByItself)

        let settled = prompt
        for index in 0..<200 {
            prompt.sessionUsed(connectedFor: 3600, at: start + Double(index + 3) * 40 * day)
        }
        #expect(prompt == settled)
    }

    @Test func aLinkFollowedBeforeTheQuestionMeansItIsNeverAsked() {
        // From Settings, say, on the first day.
        var prompt = SupportPrompt()
        prompt.followStarLink(at: start)
        for index in 0..<50 {
            prompt.sessionUsed(connectedFor: 3600, at: start + Double(index) * day)
        }
        #expect(!prompt.isAsking)
        #expect(prompt.usefulSessions == 0)
        // The first time is the one that is kept.
        prompt.followStarLink(at: start + 9 * day)
        #expect(prompt.starLinkFollowed == start)
    }

    @Test func notNowWithNoQuestionOnShowIsNothing() {
        var prompt = prompt(after: 2)
        let before = prompt
        prompt.decline(at: start + day)
        #expect(prompt == before)
    }

    @Test func aClockSetBackOnlyMakesTheWaitLonger() {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start - 30 * day)
        #expect(!prompt.isAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        #expect(prompt.isAsking)
    }

    @Test func itIsSavedAndReadBackAsItWas() throws {
        var prompt = prompt(after: Rule.sessionsBeforeAsking)
        prompt.sessionUsed(connectedFor: useful, at: start + 2 * day)
        prompt.decline(at: start + 3 * day)
        prompt.sessionUsed(connectedFor: useful, at: start + 4 * day)
        let data = try JSONEncoder().encode(prompt)
        #expect(try JSONDecoder().decode(SupportPrompt.self, from: data) == prompt)
    }

    @Test func whatAnOlderVersionSavedIsReadAsFarAsItGoes() throws {
        let saved = Data(#"{"timesDeclined": 1, "somethingLaterVersionsAdd": true}"#.utf8)
        let prompt = try JSONDecoder().decode(SupportPrompt.self, from: saved)
        #expect(prompt.timesDeclined == 1)
        #expect(prompt.usefulSessions == 0)
        #expect(prompt.countingSince == nil)
        #expect(prompt.starLinkFollowed == nil)
        #expect(!prompt.isAsking)
    }
}
