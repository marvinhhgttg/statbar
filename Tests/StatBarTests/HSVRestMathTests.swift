import XCTest
@testable import StatBar

final class HSVRestMathTests: XCTestCase {
    private var now: Date { ISO8601DateFormatter().date(from: "2026-11-29T08:00:00Z")! }
    private var table: [HSVTableTeam] {
        (1...18).map { rank in HSVTableTeam(name: rank == 13 ? "Hamburger SV" : "Team \(rank)",
            points: (18 - rank) * 3, played: 11, goalDifference: 18 - rank, rank: rank) }
    }
    private func game(_ id: Int = 1, home: String = "Team 1", away: String = "Team 2",
                      day: Int = 0, finished: Bool = false, hs: Int? = nil, awayScore: Int? = nil) -> HSVFixture {
        HSVFixture(id: id, home: home, away: away, kickoff: now.addingTimeInterval(Double(day) * 86400 + 3600),
            finished: finished, homeScore: hs, awayScore: awayScore, round: 12, sourceUpdate: nil)
    }
    private func input(_ games: [HSVFixture] = [], at: Date? = nil, source: Bool? = true, round: Int? = 12,
                       standings: [HSVTableTeam]? = nil) -> HSVAnalysisInput {
        HSVAnalysisInput(assembledAt: at ?? now, season: 2026, table: standings ?? table, round: round,
            fixtures: games, ownGame: games.first(where: \.involvesHSV), nextGame: nil, hsvForm: [], opponentForm: [],
            hasWeekendGames: true, stale: false, lastScoreNetwork: nil, lastTableNetwork: nil,
            tableMatchesCompletedResults: source)
    }
    func testEmptyRemainingHasExactlyOneCombination() throws {
        let value = try HSVRestMath.enumerate(table: table, games: [], ownID: nil)
        XCTAssertEqual(value.bounds.count, 1)
        XCTAssertEqual(value.bounds.min16, 9)
        XCTAssertEqual(value.bounds.max16, 9)
        XCTAssertTrue(value.example.isEmpty)
    }
    func testOneGameEnumeratesAllThreeOutcomes() throws {
        XCTAssertEqual(try HSVRestMath.enumerate(table: table, games: [game()], ownID: nil).bounds.count, 3)
    }
    func testTwoGamesEnumerateNineJointOutcomes() throws {
        let games = [game(), game(2, home: "Team 16", away: "Team 18")]
        XCTAssertEqual(try HSVRestMath.enumerate(table: table, games: games, ownID: nil).bounds.count, 9)
    }
    func testNineGamesEnumerate19683Combinations() throws {
        let games = stride(from: 0, to: 18, by: 2).enumerated().map { index, offset in
            game(index, home: table[offset].name, away: table[offset + 1].name)
        }
        XCTAssertEqual(try HSVRestMath.enumerate(table: table, games: games, ownID: nil).bounds.count, 19683)
    }
    func testTopMatchLeavesGap16Constant() throws {
        let value = try HSVRestMath.enumerate(table: table, games: [game()], ownID: nil)
        XCTAssertEqual(value.bounds.min16, 9)
        XCTAssertEqual(value.bounds.max16, 9)
        XCTAssertEqual(value.optimumCount, 3)
    }
    func testBottomMatchCanChangeGap16() throws {
        let value = try HSVRestMath.enumerate(table: table, games: [game(home: "Team 16", away: "Team 18")], ownID: nil)
        XCTAssertEqual(value.bounds.min16, 6)
        XCTAssertEqual(value.bounds.max16, 9)
        XCTAssertEqual(value.example.first?.outcome, "Auswärtssieg")
    }
    func testConditionalHSVCountsOtherMatchesToo() throws {
        let own = game(1, home: "Hamburger SV", away: "Team 16")
        let other = game(2, home: "Team 1", away: "Team 2")
        let value = try HSVRestMath.enumerate(table: table, games: [own, other], ownID: own.id)
        XCTAssertEqual(value.conditional.map { $0.bounds.count }, [3, 3, 3])
        XCTAssertEqual(value.conditional.map { $0.bounds.minHSV }, [18, 16, 15])
    }
    func testAwayHSVConditionIsNotReversed() throws {
        let own = game(home: "Team 16", away: "Hamburger SV")
        let value = try HSVRestMath.enumerate(table: table, games: [own], ownID: own.id)
        XCTAssertEqual(value.conditional.map { $0.bounds.minHSV }, [18, 16, 15])
    }
    func testTodayAndWholeRoundAreDifferentScopes() throws {
        let value = try HSVRestMath.build(input: input([game(), game(2, home: "Team 16", away: "Team 18", day: 1)]), previous: nil)
        XCTAssertEqual(value.todayCount, 1)
        XCTAssertEqual(value.today?.min16, 9)
        XCTAssertEqual(value.today?.max16, 9)
        XCTAssertEqual(value.rest?.min16, 6)
        XCTAssertEqual(value.rest?.max16, 9)
    }
    func testUnverifiedSourceDoesNotProduceCertainty() throws {
        let value = try HSVRestMath.build(input: input([game()], source: false), previous: nil)
        XCTAssertNil(value.rest)
        XCTAssertNil(value.today)
        XCTAssertTrue(value.optimumExample.isEmpty)
    }
    func testOldSnapshotWithoutSourceVerificationIsConservative() throws {
        XCTAssertNil(try HSVRestMath.build(input: input([game()], source: nil), previous: nil).rest)
    }
    func testDuplicateMatchIDRejected() {
        XCTAssertThrowsError(try HSVRestMath.enumerate(table: table, games: [game(), game()], ownID: nil))
    }
    func testClubCannotBeCountedTwiceInOneOpenRound() {
        let games = [game(), game(2, home: "Team 1", away: "Team 3")]
        XCTAssertThrowsError(try HSVRestMath.enumerate(table: table, games: games, ownID: nil))
    }
    func testFinishedGameCannotBeAddedAgain() {
        XCTAssertThrowsError(try HSVRestMath.enumerate(table: table, games: [game(finished: true, hs: 1, awayScore: 0)], ownID: nil))
    }
    func testNoPreviousSnapshotInvented() { XCTAssertNil(HSVRestMath.comparison(input: input(), previous: nil)) }
    func testDifferentRoundCannotBeCompared() {
        let previous = HSVPriorSnapshot(input: input(at: now.addingTimeInterval(-86400), round: 11))
        XCTAssertNil(HSVRestMath.comparison(input: input(), previous: previous))
    }
    func testEarlierMatchingSnapshotIsCompared() throws {
        var oldTable = table
        oldTable[12] = HSVTableTeam(name: "Hamburger SV", points: 14, played: 10, goalDifference: 5, rank: 13)
        let previous = HSVPriorSnapshot(input: input(at: now.addingTimeInterval(-86400), standings: oldTable))
        let comparison = try XCTUnwrap(HSVRestMath.comparison(input: input(), previous: previous))
        XCTAssertEqual([comparison.oldPoints, comparison.newPoints], [14, 15])
        XCTAssertEqual([comparison.oldGap16, comparison.newGap16], [8, 9])
    }
    func testFutureSnapshotNotUsedAsBefore() {
        XCTAssertNil(HSVRestMath.comparison(input: input(), previous: HSVPriorSnapshot(input: input(at: now.addingTimeInterval(60)))))
    }
    func testMissingScoreDoesNotInventAwardedPoints() {
        let note = HSVRestMath.finished(input: input([game(finished: true)]), previous: nil).first
        XCTAssertNil(note?.delta16Effect)
        XCTAssertTrue(note?.pointsText.contains("Endstand fehlt") == true)
    }
    func testOwnDrawHasOnePointIsolatedEffect() {
        let own = game(home: "Hamburger SV", away: "Team 1", finished: true, hs: 1, awayScore: 1)
        XCTAssertEqual(HSVRestMath.finished(input: input([own]), previous: nil).first?.delta16Effect, 1)
    }
    func testFinishedResultMarkedNewOnlyWhenPreviouslyOpen() {
        let before = game(home: "Hamburger SV", away: "Team 1")
        let after = game(home: "Hamburger SV", away: "Team 1", finished: true, hs: 0, awayScore: 0)
        let previous = HSVPriorSnapshot(input: input([before], at: now.addingTimeInterval(-60)))
        XCTAssertEqual(HSVRestMath.finished(input: input([after]), previous: previous).first?.newSincePrevious, true)
    }
    private func accountedSeason(stale: Bool = false) -> ([HSVTableTeam], [Match]) {
        var games: [Match] = []
        var standings: [HSVTableTeam] = []
        for offset in stride(from: 0, to: 18, by: 2) {
            let home = table[offset].name
            let away = table[offset + 1].name
            games.append(Match(sport: .soccer, league: "ger.1", homeTeam: home, awayTeam: away,
                homeScore: 1, awayScore: 0, status: "final", gameClock: "FT",
                detail: stale ? "Abruf fehlgeschlagen" : "", homeLogo: nil, awayLogo: nil,
                kickoff: now, gameURL: nil, homeColor: nil, awayColor: nil,
                espnEventID: "oldb:\(offset)", homeTeamID: nil, awayTeamID: nil, stage: nil))
            standings.append(HSVTableTeam(name: home, points: 3, played: 1, goalDifference: 1, rank: 0))
            standings.append(HSVTableTeam(name: away, points: 0, played: 1, goalDifference: -1, rank: 0))
        }
        standings.sort { a, b in a.points == b.points ? a.name < b.name : a.points > b.points }
        standings = standings.enumerated().map { i, row in
            HSVTableTeam(name: row.name, points: row.points, played: row.played, goalDifference: row.goalDifference, rank: i + 1)
        }
        return (standings, games)
    }
    func testCompleteConsistentSeasonIsAccepted() {
        let (standings, games) = accountedSeason()
        XCTAssertTrue(HSVRestMath.tableIsAccountedFor(standings, season: games))
    }
    func testStaleSeasonIsNotGivenJointCertainty() {
        let (standings, games) = accountedSeason(stale: true)
        XCTAssertFalse(HSVRestMath.tableIsAccountedFor(standings, season: games))
    }
    func testMissingSeasonResultIsRejected() {
        let (standings, games) = accountedSeason()
        XCTAssertFalse(HSVRestMath.tableIsAccountedFor(standings, season: Array(games.dropLast())))
    }
    func testSourceAccountingRejectsEmptySeason() { XCTAssertFalse(HSVRestMath.tableIsAccountedFor(table, season: [])) }
    func testNoDrawRecommendationIsExplicit() {
        let wish = HSVWish(fixture: game(), preferred: ["Heimsieg", "Auswärtssieg"], variants: [])
        XCTAssertTrue(wish.recommendation.contains("Kein Unentschieden"))
    }
    func testOldReportJSONStillDecodesWithoutNewFields() throws {
        let packet = input()
        let report = HSVAnalysisReport(id: "test", createdAt: now, phase: "Test", input: packet,
            baseline: try HSVAnalysisMath.projection(table: table, label: "Basis"), scenarios: [], wishes: [],
            narrative: "Test", engine: "Regelbasiert", note: nil)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: Any])
        object.removeValue(forKey: "supplement")
        var oldInput = try XCTUnwrap(object["input"] as? [String: Any])
        oldInput.removeValue(forKey: "tableMatchesCompletedResults")
        object["input"] = oldInput
        let decoded = try JSONDecoder().decode(HSVAnalysisReport.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(decoded.supplement)
        XCTAssertNil(decoded.input.tableMatchesCompletedResults)
    }
    func testSupplementRoundTrip() throws {
        let value = try HSVRestMath.build(input: input([game()]), previous: nil)
        let restored = try JSONDecoder().decode(HSVSupplement.self, from: JSONEncoder().encode(value))
        XCTAssertEqual(restored.rest?.count, 3)
    }
}
