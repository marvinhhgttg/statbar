import Foundation
import XCTest
@testable import StatBar

final class UnifiedLeagueTableTests: XCTestCase {
    func testCompactColumnsAreExactlyRequested() {
        XCTAssertEqual(StatBarTableLayout.fields(detailed: false), [.played, .goals, .points])
    }
    func testLegacyDetailedColumnsAreExactlyRequested() {
        XCTAssertEqual(StatBarTableLayout.fields(detailed: true), [.played, .wins, .draws, .losses, .goals, .points, .form])
    }
    func testLegacyNarrowDetailedUsesCards() {
        XCTAssertEqual(StatBarTableLayout.kind(width: 420, detailed: true, scale: 1), .cards)
        XCTAssertEqual(StatBarTableLayout.kind(width: 580, detailed: true, scale: 1), .cards)
    }
    func testLegacyWideDetailedUsesColumns() {
        XCTAssertEqual(StatBarTableLayout.kind(width: 1000, detailed: true, scale: 1), .columns)
    }
    func testCompactFitsMenuWidth() {
        XCTAssertEqual(StatBarTableLayout.kind(width: 420, detailed: false, scale: 1), .columns)
    }
    func testLegacyLargeTypeChangesLayoutInsteadOfClipping() {
        XCTAssertEqual(StatBarTableLayout.kind(width: 800, detailed: true, scale: 1.4), .cards)
    }
    func testLegacyNarrowCardsUseThreeMetricsPerRow() {
        XCTAssertEqual(StatBarTableLayout.gridColumns(width: 320, detailed: true, scale: 1), 3)
        XCTAssertEqual(StatBarTableLayout.gridColumns(width: 580, detailed: true, scale: 1), 6)
    }
    func testWinsDrawsLosses() { XCTAssertEqual(StatBarTableValues.record("4-1-6"), ["4", "1", "6"]) }
    func testUnknownRecordNeverInventsZeroes() {
        XCTAssertEqual(StatBarTableValues.record(""), ["–", "–", "–"])
        XCTAssertEqual(StatBarTableValues.record("4-1"), ["–", "–", "–"])
        XCTAssertEqual(StatBarTableValues.record("4-x-6"), ["–", "–", "–"])
    }
    func testGoalRatioIsNotGoalDifference() {
        XCTAssertEqual(StatBarTableValues.goals(for: 18, against: 21), "18:21")
    }
    func testMissingGoalTotalsNotReconstructed() {
        XCTAssertEqual(StatBarTableValues.goals(for: nil, against: 21), "–")
        XCTAssertEqual(StatBarTableValues.goals(for: 18, against: nil), "–")
    }
    func testFormPadsMissingGames() {
        XCTAssertEqual(StatBarTableValues.form(["S", "U"]), ["S", "U", "–", "–", "–"])
    }
    func testFormKeepsNewestFirstAndFiveOnly() {
        XCTAssertEqual(StatBarTableValues.form(["N", "U", "S", "S", "N", "U"]), ["N", "U", "S", "S", "N"])
    }
    func testInvalidFormIsUnknownNotDraw() {
        XCTAssertEqual(StatBarTableValues.form(["X"]).first, "–")
    }
}
