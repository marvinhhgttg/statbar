import AppKit
import XCTest
@testable import StatBar

final class NotchSideLayoutTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let left = CGRect(x: 0, y: 944, width: 666, height: 38)
    private let right = CGRect(x: 846, y: 944, width: 666, height: 38)

    func testPanelsStayBesideNotchAndInsideTopBand() throws {
        let frames = try XCTUnwrap(NotchSideLayout.frames(screen: screen, leftArea: left, rightArea: right, topInset: 38))
        XCTAssertTrue(left.contains(frames.left))
        XCTAssertTrue(right.contains(frames.right))
        XCTAssertLessThanOrEqual(frames.left.maxX, 664)
        XCTAssertGreaterThanOrEqual(frames.right.minX, 848)
        XCTAssertGreaterThanOrEqual(frames.left.minY, 944)
        XCTAssertGreaterThanOrEqual(frames.right.minY, 944)
        XCTAssertEqual(frames.left.width, 106)
        XCTAssertEqual(frames.left.height, 38)
    }
    func testExternalScreenWithoutNotchReturnsNil() {
        XCTAssertNil(NotchSideLayout.frames(screen: screen, leftArea: left, rightArea: right, topInset: 0))
    }
    func testOverlappingAreasReturnNil() {
        XCTAssertNil(NotchSideLayout.frames(screen: screen, leftArea: screen, rightArea: screen, topInset: 38))
    }
    func testNegativeGlobalOriginWorks() throws {
        let offset = CGPoint(x: -2000, y: 200)
        let frames = try XCTUnwrap(NotchSideLayout.frames(
            screen: screen.offsetBy(dx: offset.x, dy: offset.y),
            leftArea: left.offsetBy(dx: offset.x, dy: offset.y),
            rightArea: right.offsetBy(dx: offset.x, dy: offset.y), topInset: 38))
        XCTAssertEqual(frames.left.maxX, 664 + offset.x)
        XCTAssertGreaterThanOrEqual(frames.left.minY, 944 + offset.y)
    }
    func testNotEnoughSpaceHidesInsteadOfOverlapping() {
        let narrow = CGRect(x: 0, y: 944, width: 60, height: 38)
        XCTAssertNil(NotchSideLayout.frames(screen: screen, leftArea: narrow, rightArea: right, topInset: 38))
    }
    func testNoPixelsBelowNotchOnShortBand() throws {
        let a = CGRect(x: 0, y: 958, width: 666, height: 24)
        let b = CGRect(x: 846, y: 958, width: 666, height: 24)
        let frames = try XCTUnwrap(NotchSideLayout.frames(screen: screen, leftArea: a, rightArea: b, topInset: 24))
        XCTAssertEqual(frames.left.height, 24)
        XCTAssertEqual(frames.left.minY, 958)
    }
    @MainActor func testTeamCodes() {
        XCTAssertEqual(NotchScoreController.shortCode("Hamburger SV"), "HSV")
        XCTAssertEqual(NotchScoreController.shortCode("Bayern Munich"), "FCB")
        XCTAssertEqual(NotchScoreController.shortCode("Bayer 04 Leverkusen"), "B04")
    }
}


final class NotchJoinedBackground16Tests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let left = CGRect(x: 0, y: 944, width: 666, height: 38)
    private let right = CGRect(x: 846, y: 944, width: 666, height: 38)
    private func frames(gap: CGFloat = 0) throws -> NotchSideFrames {
        try XCTUnwrap(NotchSideLayout.frames(screen: screen, leftArea: left, rightArea: right,
                                            topInset: 38, gap: gap))
    }
    func testZeroGapHasContinuousBackgroundAcrossCamera() throws {
        let content = try frames()
        let bridge = try XCTUnwrap(NotchSideLayout.connectorFrame(for: content, backingScale: 2))
        XCTAssertEqual(bridge.minX, content.left.maxX - 0.5)
        XCTAssertEqual(bridge.maxX, content.right.minX + 0.5)
        XCTAssertEqual(bridge.minY, content.left.minY)
        XCTAssertEqual(bridge.height, content.left.height)
    }
    func testEveryContentGapKeepsSafeContentButNoBackgroundGap() throws {
        for gap in 0...24 {
            let content = try frames(gap: CGFloat(gap))
            let before = content
            let bridge = try XCTUnwrap(NotchSideLayout.connectorFrame(for: content, backingScale: 2))
            XCTAssertEqual(content, before)
            XCTAssertTrue(left.contains(content.left))
            XCTAssertTrue(right.contains(content.right))
            XCTAssertLessThan(bridge.minX, content.left.maxX)
            XCTAssertGreaterThan(bridge.maxX, content.right.minX)
            XCTAssertLessThanOrEqual(bridge.minX, left.maxX)
            XCTAssertGreaterThanOrEqual(bridge.maxX, right.minX)
        }
    }
    func testSeamOverlapIsOnePhysicalPixelAtEveryScale() throws {
        let content = try frames()
        for scale in [CGFloat(1), CGFloat(2), CGFloat(3)] {
            let bridge = try XCTUnwrap(NotchSideLayout.connectorFrame(for: content, backingScale: scale))
            XCTAssertEqual((content.left.maxX - bridge.minX) * scale, 1, accuracy: 0.0001)
            XCTAssertEqual((bridge.maxX - content.right.minX) * scale, 1, accuracy: 0.0001)
        }
    }
    func testNegativeScreenOriginTranslatesBridgeWithoutResizing() throws {
        let content = try frames()
        let bridge = try XCTUnwrap(NotchSideLayout.connectorFrame(for: content, backingScale: 2))
        let moved = NotchSideFrames(left: content.left.offsetBy(dx: -2000, dy: 200),
                                   right: content.right.offsetBy(dx: -2000, dy: 200))
        XCTAssertEqual(NotchSideLayout.connectorFrame(for: moved, backingScale: 2),
                       bridge.offsetBy(dx: -2000, dy: 200))
    }
    func testShortBandNeverPaintsBelowContentBand() throws {
        let content = try XCTUnwrap(NotchSideLayout.frames(screen: screen,
            leftArea: CGRect(x: 0, y: 958, width: 666, height: 24),
            rightArea: CGRect(x: 846, y: 958, width: 666, height: 24), topInset: 24))
        let bridge = try XCTUnwrap(NotchSideLayout.connectorFrame(for: content, backingScale: 2))
        XCTAssertEqual(bridge.minY, 958)
        XCTAssertEqual(bridge.maxY, screen.maxY)
    }
    func testInvalidDisplayScalesAreRejected() throws {
        let content = try frames()
        for scale in [CGFloat(0), CGFloat(-1), CGFloat.nan, CGFloat.infinity] {
            XCTAssertNil(NotchSideLayout.connectorFrame(for: content, backingScale: scale))
        }
    }
    func testInvalidOrMismatchedContentFramesAreRejected() throws {
        let content = try frames()
        let invalid = [NotchSideFrames(left: content.left, right: content.right.offsetBy(dx: 0, dy: 1)),
                       NotchSideFrames(left: content.left, right: content.left),
                       NotchSideFrames(left: .zero, right: content.right),
                       NotchSideFrames(left: CGRect(x: CGFloat.nan, y: 944, width: 106, height: 38), right: content.right)]
        for item in invalid { XCTAssertNil(NotchSideLayout.connectorFrame(for: item, backingScale: 2)) }
    }
    @MainActor
    func testConnectorCannotCaptureClicksFocusOrDrawShadow() {
        _ = NSApplication.shared
        let panel = NotchScoreController.makeConnectorPanel()
        defer { panel.close() }
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertFalse(panel.hasShadow)
        XCTAssertTrue(panel.isOpaque)
        XCTAssertEqual(panel.backgroundColor, NSColor.black)
        XCTAssertEqual(panel.level, NSWindow.Level.statusBar)
        let requested = NSRect(x: -200, y: 944, width: 220, height: 38)
        XCTAssertEqual(panel.constrainFrameRect(requested, to: nil), requested)
    }
}
