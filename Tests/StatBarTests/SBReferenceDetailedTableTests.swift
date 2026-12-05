import Foundation
import XCTest
@testable import StatBar

final class SBReferenceDetailedTableTests: XCTestCase, @unchecked Sendable {
    private var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }
    private func row(age: TimeInterval = 10) -> StandingsRow {
        var value = StandingsRow(rank: "1", team: "Hamburger SV", played: "13", record: "4-5-4", goalDiff: "+3", points: "17", isMatchTeam: false)
        value.goalsFor = 20; value.goalsAgainst = 17
        value.tableFetchedAt = now.addingTimeInterval(-age); value.isTableFresh = true; value.isProvisionalLive = true
        value.liveScore = ProvisionalLiveScore(home: 0, away: 0, isHomeTeam: true)
        return value
    }
    func testReferenceColumnOrder() {
        XCTAssertEqual(SBReferenceTableField.allCases.map(\.title), ["SP", "S", "U", "N", "+/-", "TD", "PKT", "Form", "Nächste"])
    }
    func testMinimumWidth() { XCTAssertEqual(SBReferenceTableLayout.minimumWidth(scale: 1), 848) }
    func testNarrowViewportKeepsAllColumns() { XCTAssertEqual(SBReferenceTableLayout.width(viewport: 420, scale: 1), 848) }
    func testWideViewportIsFilled() { XCTAssertEqual(SBReferenceTableLayout.width(viewport: 1100, scale: 1), 1100) }
    func testLargeTextScalesMinimumWidth() { XCTAssertEqual(SBReferenceTableLayout.minimumWidth(scale: 1.5), 1272) }
    func testTeamAndFieldsExactlyFit() {
        let width: CGFloat = 1100
        XCTAssertEqual(SBReferenceTableLayout.teamWidth(total: width, scale: 1) + SBReferenceTableLayout.fixedWidth(scale: 1), width)
    }
    func testInvalidLayoutInputsRemainFinite() {
        XCTAssertTrue(SBReferenceTableLayout.width(viewport: .nan, scale: .infinity).isFinite)
        XCTAssertEqual(SBReferenceTableLayout.scale(-1), 1)
    }
    func testGoalsAndDifferenceAreSeparate() {
        let value = row()
        XCTAssertEqual(SBReferenceTableValues.value(.goals, row: value), "20-17")
        XCTAssertEqual(SBReferenceTableValues.value(.difference, row: value), "+3")
    }
    func testMissingGoalsNotInvented() {
        XCTAssertEqual(SBReferenceTableValues.goals(for: nil, against: 17), "–")
        XCTAssertEqual(SBReferenceTableValues.goals(for: -1, against: 17), "–")
    }
    func testDifferenceNormalizesSigns() {
        XCTAssertEqual(SBReferenceTableValues.difference("24"), "+24")
        XCTAssertEqual(SBReferenceTableValues.difference("−4"), "-4")
        XCTAssertEqual(SBReferenceTableValues.difference("0"), "0")
        XCTAssertEqual(SBReferenceTableValues.difference(""), "–")
    }
    func testPointsKeepTheirSourceSign() {
        XCTAssertEqual(SBReferenceTableValues.points("-3"), "-3")
        XCTAssertEqual(SBReferenceTableValues.points("37"), "37")
        XCTAssertEqual(SBReferenceTableValues.points(""), "–")
    }
    func testCountsDoNotInventZeroes() {
        XCTAssertEqual(SBReferenceTableValues.count(""), "–")
        XCTAssertEqual(SBReferenceTableValues.count("-1"), "–")
        XCTAssertEqual(SBReferenceTableValues.count("0"), "0")
    }
    func testRecordUsesExistingValidatedValues() {
        XCTAssertEqual(SBReferenceTableValues.value(.wins, row: row()), "4")
        XCTAssertEqual(SBReferenceTableValues.value(.draws, row: row()), "5")
        XCTAssertEqual(SBReferenceTableValues.value(.losses, row: row()), "4")
    }
    func testNewestFormIsRightmost() { XCTAssertEqual(SBReferenceTableValues.form(["N", "U", "S", "S", "N"]), ["N", "S", "S", "U", "N"]) }
    func testMissingOlderFormSlotsAreOnLeft() { XCTAssertEqual(SBReferenceTableValues.form(["S", "U"]), ["–", "–", "–", "U", "S"]) }
    func testUnknownFormIsNotDraw() { XCTAssertEqual(SBReferenceTableValues.form(["X"]).last, "–") }
    func testOnlyFiveFormSlots() { XCTAssertEqual(SBReferenceTableValues.form(["S", "U", "N", "U", "S", "N"]).count, 5) }
    func testNextOpponentKeepsFullName() { XCTAssertEqual(SBReferenceTableValues.opponent("1. FC Nürnberg · 05.12.2026, 13:00"), "1. FC Nürnberg") }
    func testMissingOpponentIsUnknown() {
        XCTAssertNil(SBReferenceTableValues.opponent(nil)); XCTAssertNil(SBReferenceTableValues.opponent("–")); XCTAssertNil(SBReferenceTableValues.opponent("Termin offen"))
    }
    func testFreshReportedScoreVisible() { XCTAssertTrue(SBReferenceTableValues.badgeVisible(row(), online: true, now: now)) }
    func testOfflineHidesBadge() { XCTAssertFalse(SBReferenceTableValues.badgeVisible(row(), online: false, now: now)) }
    func testOldScoreHidesBadge() { XCTAssertFalse(SBReferenceTableValues.badgeVisible(row(age: 91), online: true, now: now)) }
    func testFutureTimestampHidesBadge() { XCTAssertFalse(SBReferenceTableValues.badgeVisible(row(age: -1), online: true, now: now)) }
    func testNoScoreDoesNotShowZeroZero() { var value = row(); value.liveScore = nil; XCTAssertFalse(SBReferenceTableValues.badgeVisible(value, online: true, now: now)) }
    func testUnconfirmedFreshnessHidesBadge() { var value = row(); value.isTableFresh = false; XCTAssertFalse(SBReferenceTableValues.badgeVisible(value, online: true, now: now)) }
    func testNonProvisionalRowHasNoBadge() { var value = row(); value.isProvisionalLive = false; XCTAssertFalse(SBReferenceTableValues.badgeVisible(value, online: true, now: now)) }
}
