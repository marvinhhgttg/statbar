import XCTest
@testable import StatBar

final class ProvisionalLiveScoreTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func activeGame(finished: Bool = false) -> OLGame {
        OLGame(matchID: 777,
            matchDateTimeUTC: ISO8601DateFormatter().string(from: now.addingTimeInterval(-30 * 60)),
            matchIsFinished: finished, lastUpdateDateTime: nil,
            group: OLGroup(groupName: "Test", groupOrderID: 1),
            team1: OLTeam(teamId: 1, teamName: "Home", shortName: nil, teamIconUrl: nil),
            team2: OLTeam(teamId: 2, teamName: "Away", shortName: nil, teamIconUrl: nil),
            matchResults: [OLResult(pointsTeam1: 0, pointsTeam2: 2, resultOrderID: 1,
                resultTypeID: 2, resultTypeKind: "After90Minutes")],
            goals: [], location: nil, numberOfViewers: nil)
    }
    private func base() throws -> [OLTableRow] {
        let rows: [[String: Any]] = [(1, "Home"), (2, "Away")].map { id, name in
            ["teamInfoId": id, "teamName": name, "matches": 0, "won": 0, "draw": 0,
             "lost": 0, "goalDiff": 0, "points": 0, "goals": 0, "opponentGoals": 0]
        }
        return try JSONDecoder().decode([OLTableRow].self, from: JSONSerialization.data(withJSONObject: rows))
    }
    private func projected(fresh: Bool = true) throws -> [StandingsRow] {
        ProvisionalLeagueTable.rows(base: try base(), games: [activeGame()], now: now, fresh: fresh)
    }
    func testHomeLead() throws {
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 2, away: 0, isHomeTeam: true)).outcome, .leading)
    }
    func testHomeDeficit() throws {
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 0, away: 2, isHomeTeam: true)).outcome, .trailing)
    }
    func testAwayLead() throws {
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 0, away: 2, isHomeTeam: false)).outcome, .leading)
    }
    func testAwayDeficit() throws {
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 2, away: 0, isHomeTeam: false)).outcome, .trailing)
    }
    func testDrawIsNeutralForBothTeams() throws {
        for isHome in [true, false] {
            XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 1, away: 1, isHomeTeam: isHome)).outcome, .draw)
        }
    }
    func testZeroZeroIsDraw() throws {
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 0, away: 0, isHomeTeam: false)).outcome, .draw)
    }
    func testHomeAwayDisplayOrderNeverFlips() throws {
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 0, away: 2, isHomeTeam: true)).text, "0:2")
        XCTAssertEqual(try XCTUnwrap(ProvisionalLiveScore(home: 0, away: 2, isHomeTeam: false)).text, "0:2")
    }
    func testNegativeScoresAreRejected() {
        XCTAssertNil(ProvisionalLiveScore(home: -1, away: 0, isHomeTeam: true))
        XCTAssertNil(ProvisionalLiveScore(home: 0, away: -1, isHomeTeam: false))
    }
    func testProjectionAssignsBothRowPerspectives() throws {
        let rows = try projected()
        let home = try XCTUnwrap(rows.first { $0.team == "Home" }?.liveScore)
        let away = try XCTUnwrap(rows.first { $0.team == "Away" }?.liveScore)
        XCTAssertEqual(home.text, "0:2"); XCTAssertEqual(away.text, "0:2")
        XCTAssertEqual(home.outcome, .trailing); XCTAssertEqual(away.outcome, .leading)
    }
    func testStaleProjectionHasNoScoreBadges() throws {
        XCTAssertTrue(try projected(fresh: false).allSatisfy { $0.liveScore == nil && !$0.isProvisionalLive })
    }
    func testHighlightPreservesScoreAndOutcome() throws {
        let rows = OpenLigaFeatures.highlight(try projected(), teams: ["Away"])
        let away = try XCTUnwrap(rows.first { $0.team == "Away" })
        XCTAssertTrue(away.isMatchTeam)
        XCTAssertEqual(away.liveScore?.outcome, .leading)
        XCTAssertEqual(away.liveScore?.text, "0:2")
    }
    func testAmbiguousDuplicateGameDoesNotGetAColoredResult() throws {
        let game = activeGame()
        let rows = ProvisionalLeagueTable.rows(base: try base(), games: [game, game], now: now, fresh: true)
        XCTAssertTrue(rows.allSatisfy { $0.liveScore == nil && !$0.isProvisionalLive })
    }
}
