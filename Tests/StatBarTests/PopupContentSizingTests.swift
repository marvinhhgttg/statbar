import XCTest
@testable import StatBar

final class PopupContentSizingTests: XCTestCase {
    func testLargeBlackTailIsLimitedToMeasuredContent() {
        XCTAssertEqual(PopupVerticalSizing.contentMaximum(available: 1200, measured: 850), 850)
    }
    func testShortContentKeepsUsableMinimum() {
        XCTAssertEqual(PopupVerticalSizing.contentMaximum(available: 1200, measured: 200), 360)
    }
    func testScreenLimitStillWins() {
        XCTAssertEqual(PopupVerticalSizing.contentMaximum(available: 700, measured: 1000), 700)
    }
    func testUnknownMeasurementDoesNotCollapseLoadingPanel() {
        XCTAssertEqual(PopupVerticalSizing.contentMaximum(available: 900, measured: 0), 900)
    }
    func testSmallScreenDoesNotOverflow() {
        XCTAssertEqual(PopupVerticalSizing.contentMaximum(available: 300, measured: 800), 300)
    }
    func testContentLimitedDragKeepsTopAndWidth() {
        let maximum = PopupVerticalSizing.contentMaximum(available: 1200, measured: 850)
        let start = CGRect(x: 420, y: 500, width: 580, height: 520)
        let result = PopupVerticalSizing.resizedFrame(start: start, downwardDelta: 800, available: maximum)
        XCTAssertEqual(result.height, 850)
        XCTAssertEqual(result.maxY, start.maxY)
        XCTAssertEqual(result.width, 580)
    }
}
