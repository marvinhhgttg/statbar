import XCTest
@testable import StatBar

final class PopupVerticalSizingTests: XCTestCase {
    func testModesUseSeparateStorageKeys() {
        XCTAssertNotEqual(PopupVerticalSizing.storageKey(notch: true), PopupVerticalSizing.storageKey(notch: false))
    }
    func testSavedHeightSurvivesNumericRoundTrip() {
        XCTAssertEqual(PopupVerticalSizing.savedHeight(740), CGFloat(740))
    }
    func testMissingOrCorruptSavedHeightsUseAutomaticMode() {
        XCTAssertNil(PopupVerticalSizing.savedHeight(0))
        XCTAssertNil(PopupVerticalSizing.savedHeight(.nan))
        XCTAssertNil(PopupVerticalSizing.savedHeight(.infinity))
    }
    func testManualHeightCanExceedOldLimit() {
        XCTAssertEqual(PopupVerticalSizing.clampedHeight(800, available: 900), 800)
    }
    func testManualHeightClampsToScreen() {
        XCTAssertEqual(PopupVerticalSizing.clampedHeight(1000, available: 780), 780)
    }
    func testMinimumHeight() {
        XCTAssertEqual(PopupVerticalSizing.clampedHeight(100, available: 900), 360)
    }
    func testSmallScreenOverridesMinimum() {
        XCTAssertEqual(PopupVerticalSizing.clampedHeight(600, available: 300), 300)
    }
    func testDraggingDownKeepsTopAndWidthFixed() {
        let start = CGRect(x: 400, y: 400, width: 580, height: 520)
        let frame = PopupVerticalSizing.resizedFrame(start: start, downwardDelta: 180, available: 850)
        XCTAssertEqual(frame.height, 700)
        XCTAssertEqual(frame.maxY, start.maxY)
        XCTAssertEqual(frame.minX, start.minX)
        XCTAssertEqual(frame.width, start.width)
    }
    func testDraggingUpShortensWithoutMovingTop() {
        let start = CGRect(x: -1000, y: 100, width: 420, height: 720)
        let frame = PopupVerticalSizing.resizedFrame(start: start, downwardDelta: -200, available: 900)
        XCTAssertEqual(frame.height, 520)
        XCTAssertEqual(frame.maxY, start.maxY)
    }
    func testDragStopsBeforeDock() {
        let start = CGRect(x: 0, y: 400, width: 420, height: 520)
        let frame = PopupVerticalSizing.resizedFrame(start: start, downwardDelta: 900, available: 880)
        XCTAssertEqual(frame.height, 880)
        XCTAssertEqual(frame.minY, 40)
    }
    func testViewportExcludesGripHeight() {
        XCTAssertEqual(PopupVerticalSizing.viewport(panelHeight: 720), 704)
    }
    func testAutomaticHeightPreservesOldCap() {
        XCTAssertEqual(PopupVerticalSizing.automaticHeight(natural: 800, available: 900), 520)
        XCTAssertEqual(PopupVerticalSizing.automaticHeight(natural: 240, available: 900), 256)
    }
    func testInvalidScreenSpaceIsRejected() {
        XCTAssertEqual(PopupVerticalSizing.clampedHeight(600, available: 0), 0)
        XCTAssertEqual(PopupVerticalSizing.clampedHeight(600, available: .nan), 0)
    }
    func testDropdownLayoutCanUseManualHeightAbove520() throws {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let visible = CGRect(x: 0, y: 30, width: 1512, height: 915)
        let frame = try XCTUnwrap(NotchDropdownLayout.frame(screen: screen, visible: visible,
            topInset: 37, centerX: 756, preferredSize: CGSize(width: 580, height: 800), maximumHeight: 907))
        XCTAssertEqual(frame.height, 800)
        XCTAssertEqual(frame.maxY, 945)
        XCTAssertEqual(frame.width, 580)
    }
}
