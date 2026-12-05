import Foundation
import XCTest
@testable import StatBar

final class HSVFanMathTests: XCTestCase {
    private func data(league: HSVSimLeague = .men, live: Bool = false, incomplete: Bool = false, date: Date = Date()) -> HSVFanData {
        let table = (0..<league.teamCount).map { i in HSVTableTeam(name: i == 0 ? league.hsvName : "Verein \(i)", points: (league.teamCount - i) * 3, played: 20, goalDifference: 0, rank: i + 1) }
        var games = stride(from: 0, to: league.teamCount, by: 2).map { i in HSVFixture(id: i + 1, home: table[i].name, away: table[i + 1].name, kickoff: date.addingTimeInterval(3600), finished: false, homeScore: nil, awayScore: nil, round: 1, sourceUpdate: nil) }
        if incomplete { games.removeLast() }
        return HSVFanData(HSVSimSnapshot(season: 2026, table: table, fixtures: games, assembledAt: date, tableNetwork: date, gamesNetwork: date, liveBasis: live, liveDefaults: live ? [1: .home] : [:], league: league))
    }
    func testSpoilerPolicy() {
        XCTAssertTrue(HSVFanMath.hideResults(enabled: true, spoiler: true))
        XCTAssertFalse(HSVFanMath.hideResults(enabled: true, spoiler: false))
        XCTAssertFalse(HSVFanMath.hideResults(enabled: false, spoiler: true))
    }
    func testTieRemainsRange() throws {
        let value = try HSVFanMath.metric(points: [10, 8, 8], hsv: 1, boundary: 3)
        XCTAssertEqual(value.rankText, "2–3"); XCTAssertEqual(value.gap, 0)
    }
    func testBoundaryOutsideTableRejected() {
        XCTAssertThrowsError(try HSVFanMath.metric(points: [4, 3], hsv: 0, boundary: 3))
    }
    func testHSVIndexOutsideTableRejected() {
        XCTAssertThrowsError(try HSVFanMath.metric(points: [4, 3], hsv: 3, boundary: 1))
    }
    func testLiveWinNotCountedTwice() throws {
        let value = data(live: true)
        let result = try HSVFanMath.variant(value, fixture: value.fixtures[0], outcome: .home, boundary: 16)
        XCTAssertEqual(result.points, try XCTUnwrap(value.own).points)
    }
    func testDrawReplacesLiveWin() throws {
        let value = data(live: true)
        let result = try HSVFanMath.variant(value, fixture: value.fixtures[0], outcome: .draw, boundary: 16)
        XCTAssertEqual(result.points, try XCTUnwrap(value.own).points - 2)
    }
    func testFutureWinAddedOnce() throws {
        let value = data()
        let result = try HSVFanMath.variant(value, fixture: value.fixtures[0], outcome: .home, boundary: 16)
        XCTAssertEqual(result.points, try XCTUnwrap(value.own).points + 3)
    }
    func testMenJointEnumerates19683() throws {
        let value = data()
        let result = try HSVFanMath.joint(value, round: 1, boundary: 16, goal: .safety, now: value.at)
        XCTAssertEqual(result.count, 19683); XCTAssertEqual(result.choices.count, 9)
        XCTAssertLessThanOrEqual(result.lowGap, result.highGap)
    }
    func testWomenJointEnumerates2187() throws {
        let value = data(league: .women)
        let result = try HSVFanMath.joint(value, round: 1, boundary: 13, goal: .safety, now: value.at)
        XCTAssertEqual(result.count, 2187); XCTAssertEqual(result.choices.count, 7)
    }
    func testIncompleteRoundRejected() {
        let value = data(incomplete: true)
        XCTAssertThrowsError(try HSVFanMath.joint(value, round: 1, boundary: 16, goal: .safety, now: value.at))
    }
    func testSeparateBoundaries() {
        let settings = HSVFanSettings()
        XCTAssertEqual(settings.boundary(.men), 16); XCTAssertEqual(settings.boundary(.women), 13)
    }
    func testWomenIdentityIsDistinct() {
        XCTAssertFalse(OpenLigaIdentity.same(HSVSimLeague.men.hsvName, HSVSimLeague.women.hsvName))
    }
    func testSettingsPersistSeparately() throws {
        var settings = HSVFanSettings(); settings.menGoal = .climb; settings.womenBoundary = 12
        let copy = try JSONDecoder().decode(HSVFanSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(copy.goal(.men), .climb); XCTAssertEqual(copy.goal(.women), .safety)
        XCTAssertEqual(copy.boundary(.women), 12); XCTAssertEqual(copy.boundary(.men), 16)
    }
    func testBothDoesNotAutoSwitch() {
        var settings = HSVFanSettings(); settings.selection = .both
        XCTAssertEqual(settings.effectiveLeague, .men)
        settings.activeLeague = .women; XCTAssertEqual(settings.effectiveLeague, .women)
        settings.selection = .men; XCTAssertEqual(settings.effectiveLeague, .men)
    }
    func testThresholdBothDirections() {
        XCTAssertTrue(HSVFanMath.thresholdCrossed(old: 4, new: 3, threshold: 3))
        XCTAssertTrue(HSVFanMath.thresholdCrossed(old: 3, new: 4, threshold: 3))
        XCTAssertFalse(HSVFanMath.thresholdCrossed(old: 3, new: 3, threshold: 3))
        XCTAssertFalse(HSVFanMath.thresholdCrossed(old: 2, new: 1, threshold: 3))
    }
    func testFreshnessAndFutureDate() {
        let now = Date()
        XCTAssertTrue(data(date: now).fresh(now: now))
        XCTAssertFalse(data(date: now.addingTimeInterval(-181)).fresh(now: now))
        XCTAssertFalse(data(date: now.addingTimeInterval(60)).fresh(now: now))
    }
    func testMissingHistoryNotInvented() {
        XCTAssertTrue(HSVFanMath.comparison(nil, data: data(), boundary: 16).contains("Kein passender"))
    }
    func testCrossLeagueComparisonRejected() {
        let men = data(), women = data(league: .women)
        let anchor = HSVFanCheckpoint(league: .men, season: men.season, at: men.at, table: men.table, boundary: 16)
        XCTAssertTrue(HSVFanMath.comparison(anchor, data: women, boundary: 13).contains("Kein passender"))
    }
    func testChangedTargetDoesNotInventGapDelta() {
        let value = data()
        let anchor = HSVFanCheckpoint(league: value.league, season: value.season, at: value.at, table: value.table, boundary: 15)
        XCTAssertTrue(HSVFanMath.comparison(anchor, data: value, boundary: 16).contains("kein Abstandsvergleich"))
    }
    func testRetentionModes() {
        let date = Date(timeIntervalSince1970: 1800000000)
        XCTAssertEqual(HSVFanMath.retentionEnd(date, mode: .none, minutes: 10), date)
        XCTAssertEqual(HSVFanMath.retentionEnd(date, mode: .minutes, minutes: 10).timeIntervalSince(date), 600)
        XCTAssertEqual(HSVFanMath.retentionEnd(date, mode: .manual, minutes: 10), .distantFuture)
        let morning = HSVFanMath.retentionEnd(date, mode: .morning, minutes: 10)
        XCTAssertGreaterThan(morning, date); XCTAssertEqual(HSVSchedule.calendar.component(.hour, from: morning), 8)
    }
    func testRecommendationsExcludeOwnGame() throws {
        let value = data()
        let wishes = try HSVFanMath.wishes(value, round: 1, boundary: 16, goal: .safety, now: value.at)
        XCTAssertEqual(wishes.count, 8); XCTAssertTrue(wishes.allSatisfy { !value.involves($0.fixture) })
    }
    func testGoalPrioritiesDiffer() {
        let value = HSVFanMetric(points: 10, best: 5, worst: 6, gap: 3)
        XCTAssertEqual(HSVFanMath.priority(value, goal: .safety).first, 3)
        XCTAssertEqual(HSVFanMath.priority(value, goal: .climb).first, -5)
    }
}
