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
