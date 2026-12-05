import XCTest
@testable import StatBar

final class HSVSimulationLeagueTests: XCTestCase {
    private var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }
    private var table: [HSVTableTeam] {
        (1...14).map { rank in
            HSVTableTeam(name: rank == 12 ? FrauenBundesliga.hsvName : "Frauenteam \(rank) (Frauen)",
                points: 31 - rank, played: 11, goalDifference: 14 - rank, rank: rank)
        }
    }
    private var games: [HSVFixture] {
        (0..<7).map { i in
            HSVFixture(id: i, home: table[2 * i].name, away: table[2 * i + 1].name,
                kickoff: now.addingTimeInterval(7 * 86400), finished: false, homeScore: nil, awayScore: nil,
                round: 12, sourceUpdate: nil)
        }
    }
    private func snapshot(_ fixtures: [HSVFixture]? = nil) -> HSVSimSnapshot {
        HSVSimSnapshot(season: 2026, table: table, fixtures: fixtures ?? games,
            assembledAt: now, tableNetwork: now, gamesNetwork: now, league: .women)
    }
    private func plan() throws -> HSVSimPlan { try HSVSimPlan.make(snapshot(), now: now) }
    private func context() throws -> HSVSimContext { try HSVSimEngine.compile(plan(), assumptions: [:]) }
    private func choices(_ value: HSVSimOutcome) -> [Int: HSVSimOutcome] {
        Dictionary(uniqueKeysWithValues: games.map { ($0.id, value) })
    }
    func testWomenHaveFourteenClubs() { XCTAssertEqual(HSVSimLeague.women.teamCount, 14) }
    func testWomenHaveSevenGames() { XCTAssertEqual(HSVSimLeague.women.gamesPerRound, 7) }
    func testWomenHaveTwentySixRounds() { XCTAssertEqual(HSVSimLeague.women.maxPlayed, 26) }
    func testWomenComparePlacesThirteenAndFourteen() { XCTAssertEqual(HSVSimLeague.women.comparisonRanks, [13,14]) }
    func testMenRulesUnchanged() {
        XCTAssertEqual(HSVSimLeague.men.teamCount, 18); XCTAssertEqual(HSVSimLeague.men.gamesPerRound, 9)
        XCTAssertEqual(HSVSimLeague.men.maxPlayed, 34); XCTAssertEqual(HSVSimLeague.men.comparisonRanks, [16,17,18])
    }
    func testSourceShortcutsSeparated() {
        XCTAssertEqual(HSVSimLeague.women.shortcut, "ffb1"); XCTAssertEqual(HSVSimLeague.men.shortcut, "bl1")
    }
    func testNamesAndLeagueIDsSeparated() {
        XCTAssertNotEqual(HSVSimLeague.women.hsvName, HSVSimLeague.men.hsvName)
        XCTAssertNotEqual(HSVSimLeague.women.rawValue, HSVSimLeague.men.rawValue)
    }
    func testWomenTableAccepted() throws { try HSVSimRules.validate(table, league: .women) }
    func testWomenTableRejectedAsMen() { XCTAssertThrowsError(try HSVSimRules.validate(table, league: .men)) }
    func testMissingWomenClubRejected() { XCTAssertThrowsError(try HSVSimRules.validate(Array(table.dropLast()), league: .women)) }
    func testSevenGamesPlan() throws { XCTAssertEqual(try plan().target.count, 7) }
    func testIncompleteWomenRoundRejected() {
        XCTAssertThrowsError(try HSVSimPlan.make(snapshot(Array(games.dropLast())), now: now))
    }
    func testDuplicateWomenGameRejected() {
        XCTAssertThrowsError(try HSVSimPlan.make(snapshot(games + [games[0]]), now: now))
    }
    func testWomenSnapshotDefaultCannotLeakIntoMen() throws {
        var source = snapshot(); source.league = .men
        XCTAssertThrowsError(try HSVSimPlan.make(source, now: now))
    }
    func testLeagueChangesSignatureEvenWithIdenticalPayload() {
        var other = snapshot(); other.league = .men
        XCTAssertNotEqual(snapshot().signature, other.signature)
    }
    func testWomenContextIsMarkedWomen() throws { XCTAssertEqual(try context().league, .women) }
    func testSevenFreeGamesEnumerate2187() throws { XCTAssertEqual(try HSVSimEngine.optimize(context(), locks: [:]).examined, 2187) }
    func testWomenLocksPreserved() throws {
        let fixed = choices(.draw), result = try HSVSimEngine.optimize(context(), locks: fixed)
        XCTAssertEqual(result.examined, 1); XCTAssertEqual(result.choices, fixed)
    }
    func testSixWomenLocksLeaveThreeVariants() throws {
        var fixed = choices(.draw); fixed.removeValue(forKey: 0)
        let result = try HSVSimEngine.optimize(context(), locks: fixed)
        XCTAssertEqual(result.examined, 3)
        for (id, value) in fixed { XCTAssertEqual(result.choices[id], value) }
    }
    func testUnknownWomenLockRejected() { XCTAssertThrowsError(try HSVSimEngine.optimize(context(), locks: [999: .draw])) }
    func testAllWomenDrawsAddFourteenPoints() throws {
        let result = try HSVSimEngine.evaluate(context(), choices: choices(.draw))
        XCTAssertEqual(result.rows.count, 14); XCTAssertEqual(result.rows.map(\.gained).reduce(0,+), 14)
        XCTAssertTrue(result.rows.allSatisfy { $0.played == 12 && $0.gained == 1 })
    }
    func testAllWomenHomeWinsAddTwentyOnePoints() throws {
        let result = try HSVSimEngine.evaluate(context(), choices: choices(.home))
        XCTAssertEqual(result.rows.map(\.gained).reduce(0,+), 21)
    }
    func testHSVAwayWinAddsThree() throws {
        let result = try HSVSimEngine.evaluate(context(), choices: choices(.away))
        XCTAssertEqual(result.rows.first { $0.name == FrauenBundesliga.hsvName }?.gained, 3)
    }
    func testPlaceThirteenRecomputedFromScenario() throws {
        let result = try HSVSimEngine.evaluate(context(), choices: choices(.away))
        XCTAssertEqual(result.projection.primaryGap, result.projection.hsvPoints - result.rows.map(\.points).sorted(by: >)[12])
    }
    func testWomenNeverFabricateGapSixteen() throws {
        let result = try HSVSimEngine.evaluate(context(), choices: choices(.draw))
        XCTAssertNil(result.projection.gap16); XCTAssertEqual(result.projection.gaps.count, 2)
    }
    func testWomenOptimumMatchesDisplayedChoices() throws {
        let c = try context(), result = try HSVSimEngine.optimize(c, locks: [:])
        XCTAssertEqual(try HSVSimEngine.evaluate(c, choices: result.choices).projection.priority, result.projection.priority)
    }
    func testMissingWomenChoiceRejected() {
        var selected = choices(.draw); selected.removeValue(forKey: 0)
        XCTAssertThrowsError(try HSVSimEngine.evaluate(context(), choices: selected))
    }
    func testMensProjectionNumbersStayStableWithExplicitBuild21Priority() throws {
        let points = Array((10...27).reversed())
        let legacy = try HSVRestMath.simulationProjection(points, hsv: 12, label: "x")
        let current = try HSVSimRules.projection(points, hsv: 12, label: "x", league: .men)
        XCTAssertEqual(legacy.hsvPoints, current.hsvPoints)
        XCTAssertEqual(legacy.gap16, current.gap16); XCTAssertEqual(legacy.gap17, current.gap17); XCTAssertEqual(legacy.gap18, current.gap18)
        XCTAssertEqual(legacy.bestRank, current.bestRank); XCTAssertEqual(legacy.worstRank, current.worstRank)
        XCTAssertEqual(current.priority, [legacy.gap16, -legacy.bestRank, -legacy.worstRank, legacy.hsvPoints, legacy.gap17, legacy.gap18])
    }
    func testWomenCannotExceedSeasonLength() {
        let oversized = table.map { HSVTableTeam(name: $0.name, points: $0.points, played: 27, goalDifference: $0.goalDifference, rank: $0.rank) }
        XCTAssertThrowsError(try HSVSimRules.validate(oversized, league: .women))
    }
    func testWomenFixtureHighlightDoesNotMatchMen() {
        XCTAssertTrue(HSVSimLeague.women.involves(games[5])); XCTAssertFalse(HSVSimLeague.men.involves(games[5]))
    }
    @MainActor func testWorkspaceUsesIndependentSessionObjects() async {
        let workspace = HSVSimWorkspace()
        let first = workspace.session
        workspace.select(.women, activate: false)
        let second = workspace.session, womenLeague = second.league
        let distinct = first !== second
        XCTAssertTrue(distinct); XCTAssertEqual(womenLeague, .women)
    }
    @MainActor func testWorkspaceReturnsSameMenSession() async {
        let workspace = HSVSimWorkspace()
        let men = workspace.session
        workspace.select(.women, activate: false); workspace.select(.men, activate: false)
        let retained = workspace.session === men
        workspace.cancel(); XCTAssertTrue(retained)
    }
    @MainActor func testWorkspaceReturnsSameWomenSession() async {
        let workspace = HSVSimWorkspace()
        workspace.select(.women, activate: false); let women = workspace.session
        workspace.select(.men, activate: false); workspace.select(.women, activate: false)
        let retained = workspace.session === women
        workspace.cancel(); XCTAssertTrue(retained)
    }
}
