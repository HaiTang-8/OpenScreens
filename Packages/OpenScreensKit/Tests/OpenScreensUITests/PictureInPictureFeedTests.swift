import CoreGraphics
import CoreVideo
import Foundation
import OpenScreensCore
import QuartzCore
import RFBTestServer
import Testing
import rootshellVNC
@testable import OpenScreensUI

/// What a Picture in Picture window is given of a session, against the
/// loopback test server: the picture the session shows, itself and not a
/// copy, as it is shown, no closer together than the window asks for.
@Suite(.serialized)
struct PictureInPictureFeedTests {

    /// A connected session to a freshly started server, with a first picture
    /// on its screen, torn down by the caller.
    private func connectedSession() async throws -> (RemoteSession, RFBTestServer, AppModel) {
        let server = RFBTestServer(image: try #require(DemoDesktop.testCard()))
        let port = try await server.start()
        let suite = FileManager.default.temporaryDirectory
            .appending(path: "OpenScreensTests-\(UUID().uuidString)").path
        let model = AppModel(
            library: LibraryStore(fileURL: nil, backupsDirectory: nil),
            settings: AppSettings(defaults: try #require(UserDefaults(suiteName: suite))),
            credentials: CredentialStore(storage: InMemorySecretStorage()))
        let computer = Computer(
            name: "Test", host: "127.0.0.1", port: Int(port), kind: .other,
            settings: .defaults(for: .other))
        let session = model.sessions.open(model.library.add(computer))
        session.viewport.viewSize = CGSize(width: 640, height: 400)
        session.start()
        let shown = await waitUntil {
            session.phase == .connected && session.engine.framebufferPresenter.presentedPicture != nil
        }
        #expect(shown, "The session never showed a picture")
        return (session, server, model)
    }

    private func waitUntil(
        timeout: Duration = .seconds(10),
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    private func desktop(_ style: DemoDesktop.Style) throws -> CGImage {
        try #require(DemoDesktop.image(width: 320, height: 200, style: style))
    }

    @Test func theWindowIsGivenThePictureTheSessionShowsAndNotACopy() async throws {
        let (session, server, model) = try await connectedSession()
        defer {
            model.sessions.close(session)
            server.stop()
        }
        let presenter = session.engine.framebufferPresenter
        var given: [CVPixelBuffer] = []
        let feed = PictureInPictureFeed(session: session) { given.append($0) }

        feed.interval = 0
        // What is on the screen already, at once: a still screen shows no
        // other.
        #expect(given.count == 1)
        #expect(given.first === presenter.presentedPicture)

        server.setImage(try desktop(.sunrise))
        #expect(await waitUntil { given.count >= 2 })
        #expect(given.last === presenter.presentedPicture, "The surface on the session's layer")
        feed.interval = nil
    }

    @Test func aWindowThatWantsNoPicturesIsGivenNone() async throws {
        let (session, server, model) = try await connectedSession()
        defer {
            model.sessions.close(session)
            server.stop()
        }
        let presenter = session.engine.framebufferPresenter
        var given = 0
        let feed = PictureInPictureFeed(session: session) { _ in given += 1 }
        #expect(feed.interval == nil)

        let shownBefore = presenter.presentedFrameCount
        server.setImage(try desktop(.sunrise))
        #expect(await waitUntil { presenter.presentedFrameCount > shownBefore })
        #expect(given == 0)

        // Asked for pictures, then not: what the session shows after that
        // is not given either.
        feed.interval = 0
        feed.interval = nil
        given = 0
        let shownThen = presenter.presentedFrameCount
        server.setImage(try desktop(.midnight))
        #expect(await waitUntil { presenter.presentedFrameCount > shownThen })
        #expect(given == 0)
    }

    /// The window is not given pictures closer together than it asks for,
    /// and once the remote screen goes still it has the last picture the
    /// session showed, not one before it.
    @Test func theWindowIsGivenNoMoreThanItAsksForAndEndsOnTheLastPicture() async throws {
        let (session, server, model) = try await connectedSession()
        defer {
            model.sessions.close(session)
            server.stop()
        }
        let presenter = session.engine.framebufferPresenter
        var given: [(time: CFTimeInterval, picture: CVPixelBuffer)] = []
        let feed = PictureInPictureFeed(session: session) { given.append((CACurrentMediaTime(), $0)) }
        feed.interval = 0.5
        #expect(given.count == 1)

        // Four changes in under a quarter of a second, then nothing.
        let shownBefore = presenter.presentedFrameCount
        for style in [DemoDesktop.Style.sunrise, .midnight, .ocean, .sunrise] {
            server.setImage(try desktop(style))
            try await Task.sleep(for: .milliseconds(60))
        }
        #expect(await waitUntil { presenter.presentedFrameCount >= shownBefore + 2 })
        try await Task.sleep(for: .seconds(1.2))

        #expect(given.last?.picture === presenter.presentedPicture)
        let gaps = zip(given.dropFirst(), given).map { $0.time - $1.time }
        #expect(gaps.allSatisfy { $0 >= 0.5 - 0.01 }, "\(gaps)")
        #expect((2...3).contains(given.count), "\(given.count) pictures given")
        feed.interval = nil
    }

    /// Nothing may be drawn while the device may be locked, a window of the
    /// system's included: the process is killed for it. A picture whose
    /// turn comes then is not given, and the window has the next one the
    /// session shows once drawing is allowed again.
    @Test func nothingIsGivenWhileTheDeviceMayBeLocked() async throws {
        let (session, server, model) = try await connectedSession()
        defer {
            VNCPresentationPolicy.isPresentationProhibited = { false }
            model.sessions.close(session)
            server.stop()
        }
        let presenter = session.engine.framebufferPresenter
        var given = 0
        let feed = PictureInPictureFeed(session: session) { _ in given += 1 }
        feed.interval = 0.5
        #expect(given == 1)

        // A change that waits for its turn, and the device locks before it.
        let shownBefore = presenter.presentedFrameCount
        server.setImage(try desktop(.sunrise))
        #expect(await waitUntil { presenter.presentedFrameCount > shownBefore })
        VNCPresentationPolicy.isPresentationProhibited = { true }
        try await Task.sleep(for: .seconds(0.8))
        #expect(given == 1)

        // Unlocked: the session shows the screen again, and the window has it.
        VNCPresentationPolicy.isPresentationProhibited = { false }
        session.deviceWasUnlocked()
        #expect(await waitUntil { given == 2 })
        feed.interval = nil
    }
}
