import XCTest
@testable import StatBar

final class HSVSimulationTests: XCTestCase {
    private var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }
    private var table: [HSVTableTeam] {
        (1...18).map { rank in
            HSVTableTeam(name: rank == 13 ? "Hamburger SV" : "Team \(rank)", points: 31 - rank,
                played: 15, goalDifference: 18 - rank, rank: rank)
        }
    }
    private func fixture(_ id: Int, home: String, away: String, round: Int = 12,
                         day: Double = 7, finished: Bool = false) -> HSVFixture {
        HSVFixture(id: id, home: home, away: away, kickoff: now.addingTimeInterval(day * 86400),
            finished: finished, homeScore: finished ? 1 : nil, awayScore: finished ? 0 : nil,
            round: round, sourceUpdate: nil)
    }
    private var games: [HSVFixture] {
        (0..<9).map { fixture($0, home: table[2 * $0].name, away: table[2 * $0 + 1].name) }
    }
    private func source(_ games: [HSVFixture]) -> HSVSimSnapshot {
        HSVSimSnapshot(season: 2026, table: table, fixtures: games, assembledAt: now, tableNetwork: now, gamesNetwork: now)
    }
    private func makePlan(_ extra: [HSVFixture] = []) throws -> HSVSimPlan {
        // Prior-round fixtures belong to a round already under way, not a new incomplete target.
        let priorMarker = extra.contains(where: { $0.round == 11 }) ?
            [fixture(999, home: "Team 4", away: "Team 5", round: 11, day: -2, finished: true)] : []
        return try HSVSimPlan.make(source(games + extra + priorMarker), now: now)
    }
    private func makeContext() throws -> HSVSimContext { try HSVSimEngine.compile(makePlan(), assumptions: [:]) }
    private func choices(_ outcome: HSVSimOutcome) -> [Int: HSVSimOutcome] {
        Dictionary(uniqueKeysWithValues: games.map { ($0.id, outcome) })
    }
    func testNextRoundUsesRoundNotWeekend() throws {
        XCTAssertEqual(try makePlan().round, 12)
    }
    func testCompleteRoundHasNineGames() throws { XCTAssertEqual(try makePlan().target.count, 9) }
    func testNineFreeGamesEnumerate19683() throws {
        XCTAssertEqual(try HSVSimEngine.optimize(makeContext(), locks: [:]).examined, 19_683)
    }
    func testAllGamesLockedExaminesOne() throws {
        let fixed = choices(.draw)
        let result = try HSVSimEngine.optimize(makeContext(), locks: fixed)
        XCTAssertEqual(result.examined, 1); XCTAssertEqual(result.choices, fixed)
    }
    func testEightLocksLeaveThreeCombinations() throws {
        var fixed = choices(.draw); fixed.removeValue(forKey: 0)
        let result = try HSVSimEngine.optimize(makeContext(), locks: fixed)
        XCTAssertEqual(result.examined, 3)
        for (id, outcome) in fixed { XCTAssertEqual(result.choices[id], outcome) }
    }
    func testUnknownLockRejected() throws {
        XCTAssertThrowsError(try HSVSimEngine.optimize(makeContext(), locks: [999: .home]))
    }
    func testAllDrawsGiveOneToEveryClub() throws {
        let result = try HSVSimEngine.evaluate(makeContext(), choices: choices(.draw))
        XCTAssertTrue(result.rows.allSatisfy { $0.gained == 1 && $0.played == 16 })
    }
    func testAllWinsDistributeTwentySevenPoints() throws {
        let result = try HSVSimEngine.evaluate(makeContext(), choices: choices(.home))
        XCTAssertEqual(result.rows.map(\.gained).reduce(0, +), 27)
    }
    func testHSVHomeLossGivesOpponentThree() throws {
        let result = try HSVSimEngine.evaluate(makeContext(), choices: choices(.away))
        XCTAssertEqual(result.rows.first { $0.name == "Hamburger SV" }?.gained, 0)
        XCTAssertEqual(result.rows.first { $0.name == "Team 14" }?.gained, 3)
    }
    func testHSVAsAwayIsNotReversed() throws {
        var modified = games
        modified[6] = fixture(6, home: "Team 14", away: "Hamburger SV")
        let plan = try HSVSimPlan.make(source(modified), now: now)
        let context = try HSVSimEngine.compile(plan, assumptions: [:])
        let result = try HSVSimEngine.evaluate(context, choices: choices(.away))
        XCTAssertEqual(result.rows.first { $0.name == "Hamburger SV" }?.gained, 3)
    }
    func testPlace16IsRecomputedNotFixedClub() throws {
        let result = try HSVSimEngine.evaluate(makeContext(), choices: choices(.away))
        let sixteenthPoints = result.rows.map(\.points).sorted(by: >)[15]
        let originalClub = try XCTUnwrap(result.rows.first { $0.name == "Team 16" })
        XCTAssertEqual(result.projection.gap16, result.projection.hsvPoints - sixteenthPoints)
        XCTAssertNotEqual(result.projection.gap16, result.projection.hsvPoints - originalClub.points)
    }
    func testPointTiesAreRangesNotExactPositions() throws {
        let result = try HSVSimEngine.evaluate(makeContext(), choices: choices(.away))
        let hsv = try XCTUnwrap(result.rows.first { $0.name == "Hamburger SV" })
        XCTAssertLessThan(hsv.bestRank, hsv.worstRank)
    }
    func testOptimumAtLeastAsGoodAsAllDraws() throws {
        let context = try makeContext()
        let optimum = try HSVSimEngine.optimize(context, locks: [:])
        let draws = try HSVSimEngine.evaluate(context, choices: choices(.draw))
        XCTAssertTrue(optimum.projection.priority == draws.projection.priority ||
            HSVAnalysisMath.better(optimum.projection.priority, than: draws.projection.priority))
        XCTAssertGreaterThan(optimum.equivalents, 0)
    }
    func testOptimumMatchesItsDisplayedChoices() throws {
        let compiled = try makeContext()
        let optimum = try HSVSimEngine.optimize(compiled, locks: [:])
        let displayed = try HSVSimEngine.evaluate(compiled, choices: optimum.choices)
        XCTAssertEqual(displayed.projection.priority, optimum.projection.priority)
    }
    func testMissingChoiceRejected() throws {
        var missing = choices(.home); missing.removeValue(forKey: 0)
        XCTAssertThrowsError(try HSVSimEngine.evaluate(makeContext(), choices: missing))
    }
    func testDuplicateGameIDsRejected() {
        XCTAssertThrowsError(try HSVSimPlan.make(source(games + [games[0]]), now: now))
    }
    func testIncompleteTargetRoundRejected() {
        XCTAssertThrowsError(try HSVSimPlan.make(source(Array(games.dropFirst())), now: now))
    }
    func testClubTwiceInTargetRoundRejected() {
        var duplicate = games; duplicate[0] = fixture(0, home: "Team 3", away: "Team 2")
        XCTAssertThrowsError(try HSVSimPlan.make(source(duplicate), now: now))
    }
    func testPriorOpenGamesRequireExplicitAssumptions() throws {
        let prior = fixture(100, home: "Team 1", away: "Team 3", round: 11, day: 1)
        let plan = try makePlan([prior])
        XCTAssertEqual(plan.prerequisites.count, 1)
        XCTAssertThrowsError(try HSVSimEngine.compile(plan, assumptions: [:]))
    }
    func testExplicitAssumptionAppliedExactlyOnce() throws {
        let prior = fixture(100, home: "Team 1", away: "Team 3", round: 11, day: 1)
        let context = try HSVSimEngine.compile(makePlan([prior]), assumptions: [100: .draw])
        let result = try HSVSimEngine.evaluate(context, choices: choices(.draw))
        let team = try XCTUnwrap(result.rows.first { $0.name == "Team 1" })
        XCTAssertEqual(team.gained, 2); XCTAssertEqual(team.played, 17)
    }
    func testFinishedGameNotAddedAgain() throws {
        let old = fixture(100, home: "Team 1", away: "Team 3", round: 11, day: -1, finished: true)
        XCTAssertTrue(try makePlan([old]).prerequisites.isEmpty)
    }
    func testLaterPostponedGameIsNotPriorAssumption() throws {
        let postponed = fixture(100, home: "Team 1", away: "Team 3", round: 11, day: 30)
        XCTAssertTrue(try makePlan([postponed]).prerequisites.isEmpty)
    }
    func testOverlappingOtherRoundIsExplicitAssumption() throws {
        let concurrent = fixture(100, home: "Team 1", away: "Team 3", round: 11, day: 7)
        XCTAssertEqual(try makePlan([concurrent]).prerequisites.count, 1)
    }
    func testUnknownEarlierDateDoesNotInventSequence() {
        let unknown = HSVFixture(id: 100, home: "Team 1", away: "Team 3", kickoff: nil, finished: false,
            homeScore: nil, awayScore: nil, round: 11, sourceUpdate: nil)
        XCTAssertThrowsError(try makePlan([unknown]))
    }
    func testWidelySpreadRoundNotMisrepresented() {
        var spread = games; spread[0] = fixture(0, home: "Team 1", away: "Team 2", day: 25)
        XCTAssertThrowsError(try HSVSimPlan.make(source(spread), now: now))
    }
    func testAlreadyStartedRoundNotChosenAsNextRound() throws {
        let past = fixture(100, home: "Hamburger SV", away: "Team 1", round: 11, day: -1)
        XCTAssertEqual(try makePlan([past]).round, 12)
        XCTAssertEqual(try makePlan([past]).prerequisites.first?.id, 100)
    }
    func testProjectionBridgeRejectsInvalidLength() {
        XCTAssertThrowsError(try HSVRestMath.simulationProjection([1, 2], hsv: 0, label: "Bad"))
    }
    func testProjectionBridgeRejectsInvalidHSVIndex() {
        XCTAssertThrowsError(try HSVRestMath.simulationProjection(Array(repeating: 0, count: 18), hsv: 18, label: "Bad"))
    }
    func testIndependentBruteForceBenchmark() throws {
        let result = try HSVSimEngine.optimize(makeContext(), locks: [:])
        XCTAssertEqual(result.projection.priority, [6, -10, -12, 21, 6, 7])
        XCTAssertEqual(result.equivalents, 81)
    }
    func testEarlierIncompleteFutureRoundWithoutHSVIsNotSkipped() {
        let earlier = games.filter { !$0.involvesHSV }.map { game in
            fixture(100 + game.id, home: game.home, away: game.away, round: 11, day: 3)
        }
        XCTAssertThrowsError(try HSVSimPlan.make(source(games + earlier), now: now))
    }
}
