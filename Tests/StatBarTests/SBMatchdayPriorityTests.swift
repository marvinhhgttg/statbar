import Foundation
import XCTest
@testable import StatBar

final class SBMatchdayPriorityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func data(_ league: HSVSimLeague = .men, open: Set<Int> = [1], live: Bool = false, duplicate: Bool = false) -> HSVFanData {
        let names = (0..<league.teamCount).map { $0 == 0 ? league.hsvName : "Team \($0 + 1)" }
        let table = names.enumerated().map { index, name in
            HSVTableTeam(name: duplicate && index == 1 ? league.hsvName : name,
                points: 24 - index + (live && index == 0 ? 3 : 0), played: 12, goalDifference: 0, rank: index + 1)
        }
        let games = (0..<league.gamesPerRound).map { index in
            HSVFixture(id: index + 1, home: names[index * 2], away: names[index * 2 + 1],
                kickoff: now.addingTimeInterval(open.contains(index + 1) ? 3600 : -3600), finished: !open.contains(index + 1),
                homeScore: !open.contains(index + 1) || live ? 1 : nil,
                awayScore: !open.contains(index + 1) || live ? 0 : nil, round: 12, sourceUpdate: nil)
        }
        let snapshot = HSVSimSnapshot(season: 2026, table: table, fixtures: games, assembledAt: now,
            tableNetwork: now, gamesNetwork: now, liveBasis: live, liveDefaults: live ? [1: .home] : [:], league: league)
        return HSVFanData(snapshot)
    }
    private func result(_ data: HSVFanData) throws -> HSVFanJoint {
        try HSVFanMath.joint(data, round: 12, boundary: data.league.boundary, goal: .safety, now: now)
    }
    func testOwnGameBelongsToChosenRound() {
        XCTAssertEqual(SBMatchdayLogic.ownGame(data(), round: 12)?.id, 1)
        XCTAssertNil(SBMatchdayLogic.ownGame(data(), round: 13))
    }
    func testOtherMensGamesExcludeHSV() {
        let d = data(); let games = SBMatchdayLogic.games(d, round: 12, othersOnly: true)
        XCTAssertEqual(games.count, 8); XCTAssertTrue(games.allSatisfy { !d.involves($0) })
    }
    func testOtherWomensGamesHaveCorrectLeagueSize() {
        let d = data(.women); XCTAssertEqual(SBMatchdayLogic.games(d, round: 12, othersOnly: true).count, 6)
    }
    func testWrongRoundDoesNotFallBackToAllGames() { XCTAssertTrue(SBMatchdayLogic.games(data(), round: 99).isEmpty) }
    func testOpenRoundSelection() { XCTAssertEqual(SBMatchdayLogic.round(data(), now: now), 12) }
    func testFinishedRoundStillHasAView() { XCTAssertEqual(SBMatchdayLogic.round(data(open: []), now: now), 12) }
    func testMissingScoreIsNotInventedZeroZero() {
        let d = data(); let text = SBMatchdayLogic.state(d.fixtures[0], data: d, now: now)
        let fixture = d.fixtures[0]
        XCTAssertNil(fixture.homeScore)
        XCTAssertNil(fixture.awayScore)
        XCTAssertNil(d.defaults[fixture.id])
        XCTAssertFalse(fixture.finished)
        XCTAssertTrue(text.hasPrefix("Geplant:"))
        XCTAssertEqual(text, fixture.state(now: now))
        XCTAssertFalse(text.contains("Live-Status bestätigt"))
    }
    func testReportedScoreIsNotClaimedConfirmedLive() {
        let d = data(live: true); let text = SBMatchdayLogic.state(d.fixtures[0], data: d, now: now)
        XCTAssertTrue(text.contains("1:0")); XCTAssertTrue(text.contains("unbestätigt"))
    }
    func testAwayOutcomeNamesAwayTeam() {
        let game = data().fixtures[0]
        XCTAssertEqual(SBMatchdayLogic.outcome(game, .away), "Sieg " + game.away)
    }
    func testJointResultReconstruction() throws {
        let d = data(); let r = try result(d)
        let proof = try SBMatchdayLogic.proof(d, result: r, boundary: 16, goal: .safety)
        XCTAssertEqual(proof.current.points, 24); XCTAssertEqual(proof.best.points, 27); XCTAssertEqual(proof.best, r.best)
    }
    func testLiveContributionReplacedNotAddedTwice() throws {
        let d = data(live: true); let r = try result(d)
        let proof = try SBMatchdayLogic.proof(d, result: r, boundary: 16, goal: .safety)
        XCTAssertEqual(proof.current.points, 27); XCTAssertEqual(proof.best.points, 27)
    }
    func testCounterfactualChangesOneGameOnly() throws {
        let d = data(); let r = try result(d)
        let proof = try SBMatchdayLogic.proof(d, result: r, boundary: 16, goal: .safety)
        let reason = try XCTUnwrap(proof.reasons.first)
        XCTAssertEqual(reason.alternatives.first { $0.outcome == .draw }?.metric.points, 25)
        XCTAssertEqual(reason.alternatives.first { $0.outcome == .away }?.metric.points, 24)
        XCTAssertEqual(reason.alternatives.first { $0.outcome == reason.chosen }?.metric, proof.best)
    }
    func testMissingChoiceRejected() throws {
        let d = data(); let r = try result(d)
        let bad = HSVFanJoint(round: r.round, count: r.count, equivalents: r.equivalents, best: r.best,
            lowGap: r.lowGap, highGap: r.highGap, choices: [:])
        XCTAssertThrowsError(try SBMatchdayLogic.proof(d, result: bad, boundary: 16, goal: .safety))
    }
    func testChangedMetricRejected() throws {
        let d = data(); let r = try result(d)
        let bad = HSVFanJoint(round: r.round, count: r.count, equivalents: r.equivalents,
            best: HSVFanMetric(points: 999, best: 1, worst: 1, gap: 999), lowGap: r.lowGap, highGap: r.highGap, choices: r.choices)
        XCTAssertThrowsError(try SBMatchdayLogic.proof(d, result: bad, boundary: 16, goal: .safety))
    }
    func testDuplicateClubRejected() throws {
        let r = try result(data())
        XCTAssertThrowsError(try SBMatchdayLogic.proof(data(duplicate: true), result: r, boundary: 16, goal: .safety))
    }
    func testWomensProofUsesItsOwnBoundary() throws {
        let d = data(.women); let r = try result(d)
        let proof = try SBMatchdayLogic.proof(d, result: r, boundary: 13, goal: .safety)
        XCTAssertEqual(proof.best, r.best); XCTAssertEqual(proof.best.points, 27)
    }
    func testNoOpenGameAddsNoFuturePoints() throws {
        let d = data(open: []); let r = try result(d)
        let proof = try SBMatchdayLogic.proof(d, result: r, boundary: 16, goal: .safety)
        XCTAssertEqual(r.count, 1); XCTAssertEqual(proof.best, proof.current); XCTAssertTrue(proof.reasons.isEmpty)
    }
}
