import XCTest
@testable import StatBar

final class HSVSimulationWomenLiveBasisTests: XCTestCase {
    private var now: Date { ISO8601DateFormatter().date(from: "2026-11-29T18:44:00Z")! }
    private func name(_ id: Int) -> String { id == 1 ? "Hamburger SV (Frauen)" : "Team \(id)" }
    private func team(_ id: Int) -> OLTeam { OLTeam(teamId: id, teamName: name(id), shortName: nil, teamIconUrl: nil) }
    private func game(_ id: Int, home: Int, away: Int, round: Int, at: Date,
                      finished: Bool, score: (Int, Int)?) -> OLGame {
        let result = score.map { [OLResult(pointsTeam1: $0.0, pointsTeam2: $0.1, resultOrderID: 2, resultTypeID: 2, resultTypeKind: "After90Minutes")] }
        return OLGame(matchID: id, matchDateTimeUTC: ISO8601DateFormatter().string(from: at), matchIsFinished: finished,
            lastUpdateDateTime: nil, group: OLGroup(groupName: "Runde", groupOrderID: round), team1: team(home), team2: team(away),
            matchResults: result, goals: nil, location: nil, numberOfViewers: nil)
    }
    private var closed: [OLGame] {
        (0..<7).map { game(100 + $0, home: 2 * $0 + 1, away: 2 * $0 + 2, round: 1,
            at: now.addingTimeInterval(-7 * 86400), finished: true, score: (1, 0)) }
    }
    private func current(_ score: (Int, Int)? = (0, 1), minutes: Double = 60, finished: Bool = false) -> OLGame {
        game(200, home: 2, away: 1, round: 2, at: now.addingTimeInterval(-minutes * 60), finished: finished, score: score)
    }
    private var future: [OLGame] {
        (0..<7).map { game(300 + $0, home: 2 * $0 + 1, away: 2 * $0 + 2, round: 3,
            at: now.addingTimeInterval(7 * 86400 + Double($0) * 3600), finished: false, score: nil) }
    }
    private func base(includes: Bool, score: (Int, Int) = (0, 1), penalty: Int = 0, asymmetric: Bool = false) -> [OLTableRow] {
        var values = Dictionary(uniqueKeysWithValues: (1...14).map { ($0, ProvisionalLeagueTable.Totals()) })
        for g in closed {
            values[g.team1.teamId]!.add(ours: g.score!.0, theirs: g.score!.1)
            values[g.team2.teamId]!.add(ours: g.score!.1, theirs: g.score!.0)
        }
        if includes {
            values[1]!.add(ours: score.1, theirs: score.0)
            if !asymmetric { values[2]!.add(ours: score.0, theirs: score.1) }
        }
        return (1...14).map { id in
            let v = values[id]!
            return OLTableRow(teamInfoId: id, teamName: name(id), matches: v.played, won: v.won, draw: v.draw,
                lost: v.lost, goalDiff: v.goals - v.against, points: v.points - (id == 1 ? penalty : 0), goals: v.goals, opponentGoals: v.against)
        }.sorted { $0.points == $1.points ? $0.teamInfoId < $1.teamInfoId : $0.points > $1.points }
    }
    private func result(includes: Bool = true, score: (Int, Int) = (0, 1), penalty: Int = 0) throws -> HSVSimLiveBasisResult {
        try build(base: base(includes: includes, score: score, penalty: penalty),
            games: closed + [current(score)] + future, now: now)
    }
    private func snapshot(_ result: HSVSimLiveBasisResult, live: Bool = true, finalized: Bool = false, stamp: Date? = nil) -> HSVSimSnapshot {
        let byID = Dictionary(uniqueKeysWithValues: result.games.map { ($0.id, $0) })
        let raw = closed + [current(finished: finalized)] + future
        let fixtures = raw.map { g in
            HSVFixture(id: g.matchID, home: g.team1.teamName, away: g.team2.teamName, kickoff: g.kickoff, finished: g.matchIsFinished,
                homeScore: g.matchIsFinished ? g.score?.0 : byID[g.matchID]?.homeScore,
                awayScore: g.matchIsFinished ? g.score?.1 : byID[g.matchID]?.awayScore, round: g.group?.groupOrderID, sourceUpdate: nil)
        }
        return HSVSimSnapshot(season: 2026, table: live ? result.live : result.completed, fixtures: fixtures,
            assembledAt: stamp ?? now, tableNetwork: stamp ?? now, gamesNetwork: stamp ?? now, basisNote: result.note,
            liveBasis: live, completedTable: live ? result.completed : nil,
            liveDefaults: live ? Dictionary(uniqueKeysWithValues: result.games.map { ($0.id, $0.outcome) }) : [:], liveGames: result.games, league: .women)
    }
    private func makePlan(_ snapshot: HSVSimSnapshot) throws -> HSVSimPlan { try HSVSimPlan.make(snapshot, now: now) }
    private func projection(_ outcome: HSVSimOutcome = .away, penalty: Int = 0) throws -> (HSVSimContext, HSVSimEvaluation) {
        let p = try makePlan(snapshot(result(penalty: penalty)))
        let context = try HSVSimEngine.compile(p, assumptions: [200: outcome])
        let choices = Dictionary(uniqueKeysWithValues: p.target.map { ($0.id, HSVSimOutcome.draw) })
        return (context, try HSVSimEngine.evaluate(context, choices: choices))
    }
    func testAlreadyInclusiveSourceNotCountedTwice() throws {
        let value = try result()
        XCTAssertEqual(value.live.first { $0.name == "Hamburger SV (Frauen)" }?.points, 6)
        XCTAssertEqual(value.completed.first { $0.name == "Hamburger SV (Frauen)" }?.points, 3)
    }
    func testNonInclusiveSourceGetsSameLivePoints() throws {
        let a = try result(), b = try result(includes: false)
        XCTAssertEqual(a.live.map(\.points), b.live.map(\.points))
    }
    func testInclusiveSourcePlayedOnce() throws { XCTAssertEqual(try result().live.first { $0.name == "Hamburger SV (Frauen)" }?.played, 2) }
    func testDefaultLiveOutcomeNotAddedToLiveBasisAgain() throws {
        let pair = try projection()
        XCTAssertEqual(pair.0.points[pair.0.hsv], 6)
        XCTAssertEqual(pair.1.rows.first { $0.name == "Hamburger SV (Frauen)" }?.points, 7)
        XCTAssertEqual(pair.1.rows.first { $0.name == "Hamburger SV (Frauen)" }?.played, 3)
    }
    func testDrawReplacesReportedWin() throws {
        let pair = try projection(.draw)
        XCTAssertEqual(pair.0.points[pair.0.hsv], 4)
        XCTAssertEqual(pair.1.rows.first { $0.name == "Hamburger SV (Frauen)" }?.points, 5)
        XCTAssertEqual(pair.1.rows.first { $0.name == "Hamburger SV (Frauen)" }?.gained, -1)
    }
    func testHomeWinReplacesReportedAwayWin() throws { let pair = try projection(.home); XCTAssertEqual(pair.0.points[pair.0.hsv], 3) }
    func testZeroZeroIsARealReportedDrawOnlyWhenPresent() throws { XCTAssertEqual(try result(score: (0, 0)).games.first?.outcome, .draw) }
    func testMissingScoreDoesNotInventZeroZero() throws {
        let r = try build(base: base(includes: false), games: closed + [current(nil)] + future, now: now)
        XCTAssertTrue(r.games.isEmpty)
    }
    func testFutureScoreNotClaimedLive() throws {
        let r = try build(base: base(includes: false), games: closed + [current(minutes: -60)] + future, now: now)
        XCTAssertTrue(r.games.isEmpty)
    }
    func testExpiredUnconfirmedLiveContributionRejected() {
        XCTAssertThrowsError(try build(base: base(includes: true), games: closed + [current(minutes: 151)] + future, now: now))
    }
    func testFinishedContributionNoLongerLive() throws {
        let r = try build(base: base(includes: true), games: closed + [current(finished: true)] + future, now: now)
        XCTAssertTrue(r.games.isEmpty); XCTAssertEqual(r.completed.first?.points, 6)
    }
    func testMissingFinalScoreNotClaimedFinished() {
        XCTAssertThrowsError(try build(base: base(includes: true), games: closed + [current(nil, finished: true)] + future, now: now))
    }
    func testSourcePointCorrectionPreserved() throws {
        let r = try result(penalty: 1)
        XCTAssertEqual(r.live.first { $0.name == "Hamburger SV (Frauen)" }?.points, 5)
        XCTAssertEqual(r.completed.first { $0.name == "Hamburger SV (Frauen)" }?.points, 2)
    }
    func testCorrectionAlsoPreservedWhenReplacingOutcome() throws { let pair = try projection(.draw, penalty: 1); XCTAssertEqual(pair.0.points[pair.0.hsv], 3) }
    func testOneSidedSourceInclusionRejected() {
        XCTAssertThrowsError(try build(base: base(includes: true, asymmetric: true), games: closed + [current()] + future, now: now))
    }
    func testLiveModePrefillsOpenReportedGame() throws {
        let p = try makePlan(snapshot(result()))
        let r = HSVSimInputRebase.apply(plan: p, oldAssumptions: [:], manual: [], oldChoices: [:], locked: [], preserve: true)
        XCTAssertEqual(r.assumptions[200], .away)
    }
    func testClosedModeDoesNotAutomaticallyPrefill() throws {
        let p = try makePlan(snapshot(result(), live: false))
        let r = HSVSimInputRebase.apply(plan: p, oldAssumptions: [:], manual: [], oldChoices: [:], locked: [], preserve: true)
        XCTAssertTrue(r.assumptions.isEmpty)
    }
    func testManualOpenOutcomeSurvivesNewReportedDraw() throws {
        let p = try makePlan(snapshot(result(score: (1, 1))))
        let r = HSVSimInputRebase.apply(plan: p, oldAssumptions: [200: .home], manual: [200], oldChoices: [:], locked: [], preserve: true)
        XCTAssertEqual(r.assumptions[200], .home)
    }
    func testAutomaticOpenOutcomeFollowsNewReportedDraw() throws {
        let p = try makePlan(snapshot(result(score: (1, 1))))
        let r = HSVSimInputRebase.apply(plan: p, oldAssumptions: [200: .away], manual: [], oldChoices: [:], locked: [], preserve: true)
        XCTAssertEqual(r.assumptions[200], .draw)
    }
    func testTargetFixSurvivesBasisChange() throws {
        let p = try makePlan(snapshot(result()))
        let r = HSVSimInputRebase.apply(plan: p, oldAssumptions: [:], manual: [], oldChoices: [300: .draw], locked: [300], preserve: true)
        XCTAssertEqual(r.choices[300], .draw); XCTAssertTrue(r.locked.contains(300))
    }
    func testFinishedGameRemovesManualAssumption() throws {
        let r = try build(base: base(includes: true), games: closed + [current(finished: true)] + future, now: now)
        let p = try makePlan(snapshot(r, finalized: true))
        let input = HSVSimInputRebase.apply(plan: p, oldAssumptions: [200: .home], manual: [200], oldChoices: [300: .draw], locked: [300], preserve: true)
        XCTAssertNil(input.assumptions[200]); XCTAssertEqual(input.choices[300], .draw); XCTAssertEqual(input.dropped, 1)
    }
    func testFormerTargetFixMovesToOpenAssumptionWhenNeeded() throws {
        let original = try makePlan(snapshot(result()))
        let moved = HSVSimPlan(snapshot: original.snapshot, round: 4, target: [], prerequisites: original.target)
        let r = HSVSimInputRebase.apply(plan: moved, oldAssumptions: [:], manual: [], oldChoices: [300: .draw], locked: [300], preserve: true)
        XCTAssertEqual(r.assumptions[300], .draw); XCTAssertTrue(r.choices.isEmpty)
    }
    func testExplicitNoPreservationKeepsOnlyNewLiveDefaults() throws {
        let p = try makePlan(snapshot(result()))
        let r = HSVSimInputRebase.apply(plan: p, oldAssumptions: [200: .home], manual: [200], oldChoices: [300: .draw], locked: [300], preserve: false)
        XCTAssertEqual(r.assumptions[200], .away); XCTAssertTrue(r.locked.isEmpty)
    }
    func testFetchTimesAloneDoNotTriggerNewBasis() throws {
        let r = try result()
        XCTAssertEqual(snapshot(r).signature, snapshot(r, stamp: now.addingTimeInterval(30)).signature)
    }
    func testChangedLiveResultChangesSignature() throws {
        let initial = try result()
        let updated = try result(score: (1, 1))
        XCTAssertNotEqual(snapshot(initial).signature, snapshot(updated).signature)
    }
    private func build(base: [OLTableRow], games: [OLGame], now: Date, allowResultBased: Bool = false) throws -> HSVSimLiveBasisResult {
        try HSVSimLiveBasisBuilder.build(base: base, games: games, now: now, allowResultBased: allowResultBased, league: .women)
    }

}
