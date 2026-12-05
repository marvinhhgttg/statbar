import XCTest
@testable import StatBar

final class TableExperienceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func row(rank: Int, points: Int = 10, name: String = "Test", score: ProvisionalLiveScore? = nil) -> StandingsRow {
        var row = StandingsRow(rank: String(rank), team: name, played: "10", record: "3-1-6", goalDiff: "-4", points: String(points), isMatchTeam: false)
        row.liveScore = score; row.isTableFresh = true; row.tableFetchedAt = now
        return row
    }
    private func fullTable() -> [StandingsRow] {
        (1...18).map { row(rank: $0, points: 40 - $0, name: $0 == 14 ? "Hamburger SV" : "Team \($0)") }
    }
    func testRanksNeedCompleteEighteenTeamTable() {
        XCTAssertNotNil(TableExperienceMath.ranks(fullTable()))
        XCTAssertNil(TableExperienceMath.ranks(Array(fullTable().prefix(17))))
    }
    func testDuplicateRanksRejected() {
        var rows = fullTable(); rows[0] = row(rank: 2, name: "Other")
        XCTAssertNil(TableExperienceMath.ranks(rows))
    }
    func testDuplicateTeamRejected() {
        var rows = fullTable(); rows[0] = row(rank: 1, name: "Team 2")
        XCTAssertNil(TableExperienceMath.ranks(rows))
    }
    func testNoInventedMovementWithoutAnchor() {
        XCTAssertNil(TableExperienceMath.movement(row(rank: 8), anchor: nil))
    }
    func testMovementUsesExplicitAnchor() {
        let anchor = TableRankAnchor(capturedAt: now, ranks: [OpenLigaIdentity.canonical("Test"): 10])
        XCTAssertEqual(TableExperienceMath.movement(row(rank: 8), anchor: anchor), 2)
        XCTAssertEqual(TableExperienceMath.movement(row(rank: 12), anchor: anchor), -2)
    }
    func testUnchangedRowDoesNotFlash() {
        XCTAssertNil(TableExperienceMath.change(old: row(rank: 1), new: row(rank: 1), at: now))
    }
    func testPointsAndRankChangesIdentifiedSeparately() throws {
        let change = try XCTUnwrap(TableExperienceMath.change(old: row(rank: 5), new: row(rank: 4, points: 13), at: now))
        XCTAssertTrue(change.rank); XCTAssertTrue(change.points); XCTAssertFalse(change.score)
    }
    func testWithdrawnScoreIsCalledCorrectionNotGoal() throws {
        let old = row(rank: 1, score: ProvisionalLiveScore(home: 2, away: 0, isHomeTeam: true))
        let new = row(rank: 1, score: ProvisionalLiveScore(home: 1, away: 0, isHomeTeam: true))
        let change = try XCTUnwrap(TableExperienceMath.change(old: old, new: new, at: now))
        XCTAssertTrue(change.text.contains("Ergebniskorrektur"))
        XCTAssertFalse(change.text.contains("Tor!"))
    }
    func testIncreasedScoreIsOnlyAReport() throws {
        let old = row(rank: 1, score: ProvisionalLiveScore(home: 0, away: 0, isHomeTeam: true))
        let new = row(rank: 1, score: ProvisionalLiveScore(home: 1, away: 0, isHomeTeam: true))
        XCTAssertTrue(try XCTUnwrap(TableExperienceMath.change(old: old, new: new, at: now)).text.contains("Spielstandmeldung"))
    }
    func testHSVUsesExistingProjectionMath() throws {
        let projection = try XCTUnwrap(TableExperienceMath.hsvProjection(fullTable()))
        XCTAssertEqual(projection.hsvPoints, 26)
        XCTAssertEqual(projection.gap16, 2)
    }
    func testIncompleteHSVTableNotGuessed() {
        XCTAssertNil(TableExperienceMath.hsvProjection(Array(fullTable().prefix(16))))
    }
    func testHSVNeighborhoodIncludesTwoRowsEitherSide() {
        let near = TableExperienceMath.neighborhood(fullTable())
        XCTAssertEqual(near.map(\.rank), ["12", "13", "14", "15", "16"])
    }
    func testNoHSVDoesNotHideOtherTeams() {
        let rows = [row(rank: 1)]
        XCTAssertEqual(TableExperienceMath.neighborhood(rows), rows)
    }
    func testOldFetchIsNotFreshEvenWhenOldFlagIsTrue() {
        XCTAssertTrue(TableExperienceMath.isFresh([row(rank: 1)], now: now))
        XCTAssertFalse(TableExperienceMath.isFresh([row(rank: 1)], now: now.addingTimeInterval(91)))
    }
    func testMissingFetchTimestampIsNotFresh() {
        var value = row(rank: 1); value.tableFetchedAt = nil
        XCTAssertFalse(TableExperienceMath.isFresh([value], now: now))
    }
    func testEmptyTableNotFresh() { XCTAssertFalse(TableExperienceMath.isFresh([], now: now)) }
    func testScrollOffsetStaysAtSamePixelWhenContentGrows() {
        XCTAssertEqual(TableExperienceMath.offset(200, document: 800, viewport: 400), 200)
        XCTAssertEqual(TableExperienceMath.offset(200, document: 1200, viewport: 400), 200)
    }
    func testScrollOffsetClampsAfterResize() {
        XCTAssertEqual(TableExperienceMath.offset(700, document: 800, viewport: 400), 400)
    }
    func testShortDocumentPinsToTop() {
        XCTAssertEqual(TableExperienceMath.offset(200, document: 100, viewport: 400), 0)
    }
    func testInvalidOffsetDoesNotLeakNaN() {
        XCTAssertEqual(TableExperienceMath.offset(.nan, document: 800, viewport: 400), 0)
    }
    func testHighlightPreservesNewMetadata() throws {
        var source = row(rank: 1); source.goalsFor = 15; source.goalsAgainst = 19
        let copy = try XCTUnwrap(OpenLigaFeatures.highlight([source], teams: ["Test"]).first)
        XCTAssertEqual(copy.goalsFor, 15); XCTAssertEqual(copy.goalsAgainst, 19)
        XCTAssertEqual(copy.tableFetchedAt, now); XCTAssertTrue(copy.isTableFresh)
    }
    func testRankAnchorRoundTripsWithoutInventingDate() throws {
        let source = TableRankAnchor(capturedAt: now, ranks: ["test": 4])
        let copy = try JSONDecoder().decode(TableRankAnchor.self, from: JSONEncoder().encode(source))
        XCTAssertEqual(copy, source)
    }
}
