import XCTest

/// The app's asking for a star, from the card at the foot of the library to
/// its answer.
///
/// The card stays until it is answered, so an answer that did nothing would
/// leave it there for good. Each test launches the app with the question
/// due, as it is after a few sessions, and answers it.
@MainActor
final class SupportUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        let data = FileManager.default.temporaryDirectory
            .appending(path: "OpenScreensUITests-\(UUID().uuidString)")
        // A library of its own with something in it, and the question due.
        app.launchEnvironment["OPENSCREENS_DATA_DIR"] = data.path
        app.launchEnvironment["OPENSCREENS_SAMPLE_DATA"] = "1"
        app.launchEnvironment["OPENSCREENS_SUPPORT"] = "ask"
        self.app = app
    }

    override func tearDown() async throws {
        app?.terminate()
    }

    private var starButton: XCUIElement { app.buttons["Star on GitHub"] }
    private var notNowButton: XCUIElement { app.buttons["Not Now"] }
    private var question: XCUIElement { app.staticTexts["OpenScreens is free and open source"] }
    private var thanks: XCUIElement { app.staticTexts["Thank you"] }

    func testNotNowPutsTheQuestionAwayAndLeavesTheLibrary() throws {
        app.launch()
        XCTAssertTrue(question.waitForExistence(timeout: 20), "the question never appeared")
        XCTAssertTrue(starButton.exists)
        // The three places to follow are part of it.
        for place in ["GitHub", "X (Twitter)", "LinkedIn"] {
            XCTAssertTrue(
                app.descendants(matching: .any).matching(
                    NSPredicate(format: "label ENDSWITH %@", "on \(place)")).firstMatch.exists,
                "no link to \(place)")
        }

        notNowButton.tap()

        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "Not Now left the question on show")
        XCTAssertFalse(starButton.exists)
        XCTAssertFalse(thanks.exists)
        // The library it lay over is as it was.
        XCTAssertTrue(app.staticTexts["Mac Studio"].exists)
    }

    func testTheStarLinkLeavesForTheProjectsPageAndThanksAreSaidOnce() throws {
        app.launch()
        XCTAssertTrue(starButton.waitForExistence(timeout: 20), "the question never appeared")

        starButton.tap()

        // The project's page opens in the browser, outside the app.
        let browser = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(browser.wait(for: .runningForeground, timeout: 20), "the browser never opened")

        app.activate()
        XCTAssertTrue(thanks.waitForExistence(timeout: 10), "no thanks after following the link")
        XCTAssertFalse(notNowButton.exists)
        XCTAssertFalse(starButton.exists)

        app.buttons["Done"].tap()
        XCTAssertTrue(thanks.waitForNonExistence(timeout: 5), "Done left the thanks on show")
        XCTAssertFalse(question.exists)
    }
}
