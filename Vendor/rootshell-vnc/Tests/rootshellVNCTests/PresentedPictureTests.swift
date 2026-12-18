import CoreGraphics
import CoreVideo
import XCTest
@testable import rootshellVNC

/// A host that shows the picture somewhere else as well is handed the
/// picture the session shows, as it is shown: the same surface, not a copy.
@MainActor
final class PresentedPictureTests: XCTestCase {

    // MARK: - High Performance

    func testTheDecodersOwnPictureIsHandedOnAsItIsShown() throws {
        let renderer = VideoBandLayerRenderer()
        renderer.setScreenSize(width: 64, height: 48)
        var handed: [CVPixelBuffer] = []
        renderer.onPicturePresented = { handed.append($0) }
        XCTAssertNil(renderer.presentedPicture)

        let picture = try surface(
            width: 64, height: 48, format: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        renderer.setBands([7: picture])

        XCTAssertEqual(handed.count, 1)
        XCTAssertTrue(handed.first === picture, "Handed on has to be the decoder's own picture")
        XCTAssertTrue(renderer.presentedPicture === picture)
    }

    func testAStitchedPictureIsHandedOnAsItIsShown() throws {
        let renderer = VideoBandLayerRenderer()
        renderer.setScreenSize(width: 64, height: 48)
        var handed: [CVPixelBuffer] = []
        var committed: [CVPixelBuffer] = []
        renderer.onPicturePresented = { handed.append($0) }
        renderer.onFrameCommitted = { buffer, _ in committed.append(buffer) }

        let top = try surface(width: 64, height: 24, format: kCVPixelFormatType_32BGRA)
        let bottom = try surface(width: 64, height: 24, format: kCVPixelFormatType_32BGRA)
        renderer.setBands([10: top, 11: bottom])

        let shown = try XCTUnwrap(handed.first)
        XCTAssertEqual(handed.count, 1)
        XCTAssertFalse(shown === top || shown === bottom)
        XCTAssertTrue(shown === committed.first, "The same stitched surface the layer was given")
        XCTAssertTrue(renderer.presentedPicture === shown)
        XCTAssertEqual(CVPixelBufferGetWidth(shown), 64)
        XCTAssertEqual(CVPixelBufferGetHeight(shown), 48)
    }

    func testNothingIsHandedOnWhileNothingMayBeShown() throws {
        let renderer = VideoBandLayerRenderer()
        renderer.setScreenSize(width: 64, height: 48)
        var handed: [CVPixelBuffer] = []
        renderer.onPicturePresented = { handed.append($0) }
        let first = try surface(
            width: 64, height: 48, format: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        renderer.setBands([7: first])

        renderer.setPresentationSuspended(true)
        let second = try surface(
            width: 64, height: 48, format: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        renderer.setBands([7: second])

        XCTAssertEqual(handed.count, 1)
        XCTAssertTrue(renderer.presentedPicture === first, "What is on the layer is still the first")

        // Shown once it may be, and handed on then.
        renderer.setPresentationSuspended(false)
        XCTAssertEqual(handed.count, 2)
        XCTAssertTrue(handed.last === second)
    }

    func testAResetLeavesNoPicture() throws {
        let renderer = VideoBandLayerRenderer()
        renderer.setScreenSize(width: 64, height: 48)
        renderer.setBands([7: try surface(
            width: 64, height: 48, format: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)])
        XCTAssertNotNil(renderer.presentedPicture)

        renderer.reset()

        XCTAssertNil(renderer.presentedPicture)
    }

    // MARK: - Standard

    func testASurfaceIsHandedOnAsItIsShown() throws {
        let presenter = FramebufferSurfacePresenter()
        var handed: [CVPixelBuffer] = []
        presenter.onPicturePresented = { handed.append($0) }
        XCTAssertNil(presenter.presentedPicture)

        let first = try surface(width: 320, height: 200, format: kCVPixelFormatType_32BGRA)
        let second = try surface(width: 320, height: 200, format: kCVPixelFormatType_32BGRA)
        presenter.present(first)
        presenter.present(second)

        XCTAssertEqual(handed.count, 2)
        XCTAssertTrue(handed.first === first)
        XCTAssertTrue(handed.last === second)
        XCTAssertTrue(presenter.presentedPicture === second)
    }

    func testAnImageShownInsteadOfASurfaceIsNotHandedOn() throws {
        let presenter = FramebufferSurfacePresenter()
        var handed: [CVPixelBuffer] = []
        presenter.onPicturePresented = { handed.append($0) }
        presenter.present(try surface(width: 320, height: 200, format: kCVPixelFormatType_32BGRA))

        presenter.present(try image(width: 320, height: 200))

        XCTAssertEqual(handed.count, 1)
        XCTAssertNil(presenter.presentedPicture, "An image is not a surface to show elsewhere")
        XCTAssertTrue(presenter.hasContents)
    }

    func testAPresenterThatWasClearedHasNoPicture() throws {
        let presenter = FramebufferSurfacePresenter()
        presenter.present(try surface(width: 320, height: 200, format: kCVPixelFormatType_32BGRA))

        presenter.clear()

        XCTAssertNil(presenter.presentedPicture)
    }

    // MARK: - Helpers

    /// An empty picture on a surface of its own, as the decoder, the
    /// stitching and the framebuffer make them.
    private func surface(width: Int, height: Int, format: OSType) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?
        let attributes: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ]
        XCTAssertEqual(
            CVPixelBufferCreate(
                kCFAllocatorDefault, width, height, format, attributes as CFDictionary, &made),
            kCVReturnSuccess)
        return try XCTUnwrap(made)
    }

    private func image(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue))
        return try XCTUnwrap(context.makeImage())
    }
}
