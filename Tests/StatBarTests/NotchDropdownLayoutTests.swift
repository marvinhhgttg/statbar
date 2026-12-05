import XCTest
@testable import StatBar

final class NotchDropdownLayoutTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let visible = CGRect(x: 0, y: 30, width: 1512, height: 915)
    private let size = CGSize(width: 420, height: 520)

    func testCentersBelowNotch() throws {
        let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: screen, visible: visible,
            topInset: 37, centerX: 756, preferredSize: size))
        XCTAssertEqual(frame.midX, 756, accuracy: 0.001)
        XCTAssertEqual(frame.width, 420, accuracy: 0.001)
    }
    func testTopTouchesBottomOfNotchBand() throws {
        let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: screen, visible: visible,
            topInset: 37, centerX: 756, preferredSize: size))
        XCTAssertEqual(frame.maxY, 945, accuracy: 0.001)
    }
    func testNegativeScreenCoordinates() throws {
        let display = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        let usable = CGRect(x: -1920, y: -160, width: 1920, height: 1003)
        let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: display, visible: usable,
            topInset: 37, centerX: -960, preferredSize: size))
        XCTAssertEqual(frame.midX, -960, accuracy: 0.001)
        XCTAssertEqual(frame.maxY, 843, accuracy: 0.001)
    }
    func testRespectsDockAndAvailableHeight() throws {
        let usable = CGRect(x: 0, y: 700, width: 1512, height: 245)
        let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: screen, visible: usable,
            topInset: 37, centerX: 756, preferredSize: size))
        XCTAssertEqual(frame.minY, 708, accuracy: 0.001)
        XCTAssertLessThan(frame.height, 520)
    }
    func testClampsWidthOnNarrowDisplay() throws {
        let display = CGRect(x: 0, y: 0, width: 360, height: 982)
        let usable = CGRect(x: 0, y: 30, width: 360, height: 915)
        let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: display, visible: usable,
            topInset: 37, centerX: 180, preferredSize: size))
        XCTAssertEqual(frame.width, 344, accuracy: 0.001)
        XCTAssertEqual(frame.midX, 180, accuracy: 0.001)
    }
    func testClampsBothHorizontalEdges() throws {
        for center in [CGFloat(0), CGFloat(1512)] {
            let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: screen, visible: visible,
                topInset: 37, centerX: center, preferredSize: size))
            XCTAssertGreaterThanOrEqual(frame.minX, 8)
            XCTAssertLessThanOrEqual(frame.maxX, 1504)
        }
    }
    func testRejectsInsufficientSpace() {
        XCTAssertNil(NotchDropdownLayout.frame(screen: screen,
            visible: CGRect(x: 0, y: 900, width: 1512, height: 45), topInset: 37,
            centerX: 756, preferredSize: size))
    }
    func testRejectsMissingNotch() {
        XCTAssertNil(NotchDropdownLayout.frame(screen: screen, visible: visible,
            topInset: 0, centerX: 756, preferredSize: size))
    }
    func testRejectsNonfiniteInput() {
        XCTAssertNil(NotchDropdownLayout.frame(screen: screen, visible: visible,
            topInset: .nan, centerX: 756, preferredSize: size))
        XCTAssertNil(NotchDropdownLayout.frame(screen: screen, visible: visible,
            topInset: 37, centerX: .infinity, preferredSize: size))
    }
    func testReducedMotionDisablesTravelAnimation() {
        XCTAssertEqual(NotchDropdownLayout.animationDuration(reduceMotion: true), 0)
        XCTAssertEqual(NotchDropdownLayout.animationDuration(reduceMotion: false), 0.24, accuracy: 0.001)
    }
}
