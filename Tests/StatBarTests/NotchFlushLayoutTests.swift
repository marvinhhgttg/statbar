import XCTest
@testable import StatBar

final class NotchFlushLayoutTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let left = CGRect(x: 0, y: 944, width: 666, height: 38)
    private let right = CGRect(x: 846, y: 944, width: 666, height: 38)
    func testFullBandTouchesTopAndBottom() throws {
        let value = try XCTUnwrap(NotchSideLayout.frames(screen: screen, leftArea: left, rightArea: right, topInset: 38, gap: 0))
        for frame in [value.left, value.right] {
            XCTAssertEqual(frame.maxY, screen.maxY)
            XCTAssertEqual(frame.minY, 944)
            XCTAssertEqual(frame.height, 38)
        }
        XCTAssertEqual(value.left.maxX, left.maxX)
        XCTAssertEqual(value.right.minX, right.minX)
    }
    func testFullBandWithOffsetScreen() throws {
        let value = try XCTUnwrap(NotchSideLayout.frames(screen: screen.offsetBy(dx: -1900, dy: 250), leftArea: left.offsetBy(dx: -1900, dy: 250), rightArea: right.offsetBy(dx: -1900, dy: 250), topInset: 38, gap: 0))
        XCTAssertEqual(value.left.maxY, 1232)
        XCTAssertEqual(value.right.minY, 1194)
        XCTAssertEqual(value.left.height, value.right.height)
    }
    func testSmallerBandStaysInsideCameraHeight() throws {
        let a = CGRect(x: 0, y: 958, width: 666, height: 24)
        let b = CGRect(x: 846, y: 958, width: 666, height: 24)
        let value = try XCTUnwrap(NotchSideLayout.frames(screen: screen, leftArea: a, rightArea: b, topInset: 24, gap: 0))
        XCTAssertEqual(value.left.height, 24)
        XCTAssertEqual(value.left.minY, 958)
        XCTAssertEqual(value.left.maxY, 982)
    }
    func testConfiguredHorizontalGapStillWorks() throws {
        let value = try XCTUnwrap(NotchSideLayout.frames(screen: screen, leftArea: left, rightArea: right, topInset: 38, preferredWidth: 130, gap: 3))
        XCTAssertEqual(value.left.width, 130)
        XCTAssertEqual(value.left.maxX, 663)
        XCTAssertEqual(value.right.minX, 849)
        XCTAssertEqual(value.left.height, 38)
    }
    func testTypographyScalesWithAvailableHeight() {
        XCTAssertEqual(NotchFlushMetrics.scale(forHeight: 38), 1)
        XCTAssertLessThan(NotchFlushMetrics.scale(forHeight: 24), 1)
        XCTAssertGreaterThan(NotchFlushMetrics.scale(forHeight: 48), 1)
        XCTAssertEqual(NotchFlushMetrics.scale(forHeight: 100), 1.25)
    }
}
