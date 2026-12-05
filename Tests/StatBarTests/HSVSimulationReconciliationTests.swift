import XCTest
@testable import StatBar

final class HSVSimulationReconciliationTests: XCTestCase {
    private func name(_ id: Int) -> String { id == 1 ? "Hamburger SV" : "Team \(id)" }
    private func team(_ id: Int, alias: Bool = false) -> OLTeam {
        OLTeam(teamId: id, teamName: alias ? "Anderer Quellname \(id)" : name(id), shortName: nil, teamIconUrl: nil)
    }
    private func round(_ number: Int, finished: Bool = true, halfOnly: Bool = false,
                       missingDate: Bool = false, alias: Bool = false) -> [OLGame] {
        (0..<9).map { index in
            let a = 2 * index + 1, b = a + 1
            let home = number == 1 ? a : b, away = number == 1 ? b : a
            let result = OLResult(pointsTeam1: number == 1 ? 1 : 0, pointsTeam2: number == 1 ? 0 : 2,
                resultOrderID: halfOnly ? 1 : 2, resultTypeID: halfOnly ? 1 : 2,
                resultTypeKind: halfOnly ? "HalfTime" : "After90Minutes")
            return OLGame(matchID: number * 100 + index, matchDateTimeUTC: missingDate ? nil :
                (number == 1 ? "2026-11-01T12:00:00Z" : "2026-11-08T12:00:00Z"),
                matchIsFinished: finished, lastUpdateDateTime: nil,
                group: OLGroup(groupName: "\(number). Spieltag", groupOrderID: number),
                team1: team(home, alias: alias), team2: team(away, alias: alias), matchResults: [result],
                goals: nil, location: nil, numberOfViewers: nil)
        }
    }
    private func row(_ id: Int, played: Int = 1, points: Int? = nil) -> OLTableRow {
        let winner = id % 2 == 1, goals = played == 1 ? 1 : 3
        return OLTableRow(teamInfoId: id, teamName: name(id), matches: played,
            won: winner ? played : 0, draw: 0, lost: winner ? 0 : played,
            goalDiff: winner ? goals : -goals, points: points ?? (winner ? 3 * played : 0),
            goals: winner ? goals : 0, opponentGoals: winner ? 0 : goals)
    }
    private func table(_ played: Int = 1) -> [OLTableRow] {
        (1...18).map { row($0, played: played) }.sorted { $0.points == $1.points ? $0.teamInfoId < $1.teamInfoId : $0.points > $1.points }
    }
    func testMatchingOfficialTableAcceptedWithoutModelNote() throws {
        let value = try HSVSimulationReconciliation.resolve(base: table(), games: round(1), allowResultBased: false)
        XCTAssertNil(value.note); XCTAssertEqual(value.table.first?.points, 3)
    }
    func testNameVariantsMatchByTeamID() throws {
        XCTAssertNil(try HSVSimulationReconciliation.resolve(base: table(), games: round(1, alias: true), allowResultBased: false).note)
    }
    func testMismatchReportsBothGameAndPointCounts() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(), games: round(1) + round(2), allowResultBased: false)) { error in
            XCTAssertTrue(error.localizedDescription.contains("1 Sp./3 Pkt."))
            XCTAssertTrue(error.localizedDescription.contains("2 Sp./6 Pkt."))
        }
    }
    func testLaggingTableNeedsExplicitOptIn() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(), games: round(1) + round(2), allowResultBased: false))
    }
    func testExactPriorTableCanBeAdvancedWithOptIn() throws {
        let value = try HSVSimulationReconciliation.resolve(base: table(), games: round(1) + round(2), allowResultBased: true)
        XCTAssertEqual(value.table.first { $0.name == "Hamburger SV" }?.points, 6)
        XCTAssertEqual(value.table.first { $0.name == "Hamburger SV" }?.played, 2)
        XCTAssertTrue(value.note?.contains("9 weitere") == true)
    }
    func testAlreadyCurrentTableIsNotCountedTwice() throws {
        let value = try HSVSimulationReconciliation.resolve(base: table(2), games: round(1) + round(2), allowResultBased: true)
        XCTAssertNil(value.note); XCTAssertEqual(value.table.first?.points, 6)
    }
    func testPendingGameNotAddedFromPrepopulatedResults() throws {
        let value = try HSVSimulationReconciliation.resolve(base: table(), games: round(1) + round(2, finished: false), allowResultBased: true)
        XCTAssertNil(value.note); XCTAssertEqual(value.table.first?.points, 3)
    }
    func testMissingSeasonResultsNotReconstructed() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(2), games: round(1), allowResultBased: true))
    }
    func testPointDeductionNotSilentlyRemoved() {
        var base = table(); base = base.map { $0.teamInfoId == 1 ? row(1, points: 2) : $0 }
        base.sort { $0.points > $1.points }
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: base, games: round(1) + round(2), allowResultBased: true))
    }
    func testAsymmetricOldMatchSetRejected() {
        var base = table(); base = base.map { $0.teamInfoId == 1 ? row(1, played: 2) : $0 }
        base.sort { $0.points > $1.points }
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: base, games: round(1) + round(2), allowResultBased: true))
    }
    func testHalfTimeNotAcceptedAsEndResult() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(), games: round(1, halfOnly: true), allowResultBased: true))
    }
    func testMissingDateDoesNotInventHistoricMatchSet() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(), games: round(1) + round(2, missingDate: true), allowResultBased: true))
    }
    func testDuplicateMatchIDsRejected() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(), games: round(1) + round(1), allowResultBased: true))
    }
    func testEmptySeasonRejected() {
        XCTAssertThrowsError(try HSVSimulationReconciliation.resolve(base: table(), games: [], allowResultBased: true))
    }
}
