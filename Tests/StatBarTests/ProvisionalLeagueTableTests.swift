import XCTest
@testable import StatBar

final class ProvisionalLeagueTableTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func game(_ id: Int, _ home: Int, _ away: Int, _ a: Int, _ b: Int,
                      finished: Bool = false, minutesAgo: Double = 30) -> OLGame {
        OLGame(matchID: id,
            matchDateTimeUTC: ISO8601DateFormatter().string(from: now.addingTimeInterval(-minutesAgo * 60)),
            matchIsFinished: finished, lastUpdateDateTime: nil,
            group: OLGroup(groupName: "Test", groupOrderID: 1),
            team1: OLTeam(teamId: home, teamName: "Team \(home)", shortName: nil, teamIconUrl: nil),
            team2: OLTeam(teamId: away, teamName: "Team \(away)", shortName: nil, teamIconUrl: nil),
            matchResults: [OLResult(pointsTeam1: a, pointsTeam2: b, resultOrderID: 1,
                resultTypeID: 2, resultTypeKind: "After90Minutes")],
            goals: [], location: nil, numberOfViewers: nil)
    }
    private var finished: [OLGame] {
        [game(1, 1, 2, 1, 0, finished: true, minutesAgo: 2_000),
         game(2, 3, 4, 0, 0, finished: true, minutesAgo: 2_000)]
    }
    private func table(_ games: [OLGame], deductions: [Int: Int] = [:]) throws -> [OLTableRow] {
        var totals: [Int: ProvisionalLeagueTable.Totals] = [:]
        for game in games {
            let score = try XCTUnwrap(game.score)
            totals[game.team1.teamId, default: .init()].add(ours: score.0, theirs: score.1)
            totals[game.team2.teamId, default: .init()].add(ours: score.1, theirs: score.0)
        }
        return try [1, 3, 4, 2].map { id in
            let value = totals[id] ?? .init()
            let json: [String: Any] = ["teamInfoId": id, "teamName": "Team \(id)",
                "matches": value.played, "won": value.won, "draw": value.draw, "lost": value.lost,
                "goalDiff": value.goals - value.against, "points": value.points - (deductions[id] ?? 0),
                "goals": value.goals, "opponentGoals": value.against]
            return try JSONDecoder().decode(OLTableRow.self, from: JSONSerialization.data(withJSONObject: json))
        }
    }
    private func row(_ id: Int, in rows: [StandingsRow]) throws -> StandingsRow {
        try XCTUnwrap(rows.first { $0.team == "Team \(id)" })
    }
    func testDrawAddsOnePointAndOnePlayedGame() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [game(3, 1, 3, 0, 0)], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: rows).points, "4")
        XCTAssertEqual(try row(3, in: rows).points, "2")
        XCTAssertEqual(try row(1, in: rows).played, "2")
        XCTAssertEqual(try row(1, in: rows).record, "1-1-0")
    }
    func testWinUpdatesGoalsAndRank() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [game(3, 2, 3, 3, 0)], now: now, fresh: true)
        XCTAssertEqual(try row(2, in: rows).points, "3")
        XCTAssertEqual(try row(2, in: rows).goalDiff, "+2")
        XCTAssertEqual(try row(2, in: rows).rank, "1")
    }
    func testAllParallelGamesAndBothTeamsAreMarked() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [game(3, 1, 3, 0, 0), game(4, 2, 4, 1, 0)], now: now, fresh: true)
        XCTAssertEqual(rows.filter(\.isProvisionalLive).count, 4)
        XCTAssertEqual(rows.map(\.team), ["Team 1", "Team 2", "Team 3", "Team 4"])
    }
    func testAlreadyIncludedGameIsNotCountedTwice() throws {
        let active = game(3, 1, 3, 2, 0)
        let rows = ProvisionalLeagueTable.rows(base: try table(finished + [active]),
            games: finished + [active], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: rows).points, "6")
        XCTAssertEqual(try row(1, in: rows).played, "2")
        XCTAssertTrue(try row(1, in: rows).isLiveProjection)
    }
    func testPartiallyIncludedParallelGamesAddOnlyMissingResult() throws {
        let a = game(3, 1, 3, 0, 0), b = game(4, 2, 4, 1, 0)
        let rows = ProvisionalLeagueTable.rows(base: try table(finished + [a]),
            games: finished + [a, b], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: rows).points, "4")
        XCTAssertEqual(try row(2, in: rows).points, "3")
        XCTAssertEqual(try row(2, in: rows).played, "2")
    }
    func testScoreCorrectionRecomputesInsteadOfAccumulating() throws {
        let base = try table(finished)
        _ = ProvisionalLeagueTable.rows(base: base, games: finished + [game(3, 1, 3, 2, 0)], now: now, fresh: true)
        let corrected = ProvisionalLeagueTable.rows(base: base, games: finished + [game(3, 1, 3, 1, 1)], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: corrected).points, "4")
        XCTAssertEqual(try row(1, in: corrected).goalDiff, "+1")
    }
    func testFinishedGamesHaveNoGreenMarker() throws {
        let games = finished + [game(3, 1, 3, 2, 0, finished: true)]
        let rows = ProvisionalLeagueTable.rows(base: try table(games), games: games, now: now, fresh: true)
        XCTAssertFalse(rows.contains(where: \.isProvisionalLive))
        XCTAssertEqual(try row(1, in: rows).points, "6")
    }
    func testFutureKickoffIsNotMarked() throws {
        XCTAssertTrue(ProvisionalLeagueTable.candidates([game(3, 1, 3, 0, 0, minutesAgo: -1)], now: now).isEmpty)
    }
    func testOldUnfinishedGameIsNotMarked() throws {
        XCTAssertTrue(ProvisionalLeagueTable.candidates([game(3, 1, 3, 0, 0, minutesAgo: 151)], now: now).isEmpty)
    }
    func testStaleSnapshotHasNoProjectionOrGreenMarkers() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [game(3, 1, 3, 0, 0)], now: now, fresh: false)
        XCTAssertEqual(try row(1, in: rows).points, "3")
        XCTAssertFalse(rows.contains(where: \.isProvisionalLive))
        XCTAssertFalse(rows.contains(where: \.isLiveProjection))
    }
    func testDuplicateMatchIDsCannotDoubleCount() throws {
        let match = game(3, 1, 3, 1, 0)
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [match, match], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: rows).points, "3")
        XCTAssertFalse(rows.contains(where: \.isLiveProjection))
    }
    func testTeamCannotPlayTwoProjectedGamesAtOnce() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [game(3, 1, 3, 1, 0), game(4, 1, 4, 2, 0)], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: rows).points, "3")
        XCTAssertFalse(rows.contains(where: \.isLiveProjection))
    }
    func testMissingCompletedResultsDisableProjection() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: [game(3, 1, 3, 1, 0)], now: now, fresh: true)
        XCTAssertFalse(rows.contains(where: \.isLiveProjection))
    }
    func testPointDeductionsArePreserved() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished, deductions: [1: 2]),
            games: finished + [game(3, 1, 3, 1, 0)], now: now, fresh: true)
        XCTAssertEqual(try row(1, in: rows).points, "4")
    }
    func testHighlightPreservesActivityAndProjectionMetadata() throws {
        let rows = ProvisionalLeagueTable.rows(base: try table(finished),
            games: finished + [game(3, 1, 3, 0, 0)], now: now, fresh: true)
        let highlighted = OpenLigaFeatures.highlight(rows, teams: ["Team 1"])
        XCTAssertTrue(try row(1, in: highlighted).isMatchTeam)
        XCTAssertTrue(try row(1, in: highlighted).isProvisionalLive)
        XCTAssertTrue(try row(1, in: highlighted).isLiveProjection)
        XCTAssertEqual(try row(1, in: rows).tableNote, try row(1, in: highlighted).tableNote)
    }
    func testRowIDDoesNotChangeWhenRankChanges() {
        let a = StandingsRow(rank: "1", team: "Test", played: "1", record: "1-0-0", goalDiff: "+1", points: "3", isMatchTeam: false)
        let b = StandingsRow(rank: "2", team: "Test", played: "1", record: "1-0-0", goalDiff: "+1", points: "3", isMatchTeam: false)
        XCTAssertEqual(a.id, b.id)
    }
}
