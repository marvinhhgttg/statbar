import Foundation
import XCTest
@testable import StatBar

final class SBPokalTests: XCTestCase {
    private func result(_ kind: String?, _ home: Int, _ away: Int, order: Int = 1, id: Int = 2) -> [String: Any] {
        var row: [String: Any] = ["pointsTeam1": home, "pointsTeam2": away, "resultOrderID": order, "resultTypeID": id]
        if let kind { row["resultTypeKind"] = kind }; return row
    }
    private func game(_ rows: [[String: Any]] = [], finished: Bool = true, goals: [[String: Any]] = [], home: String = "Hamburger SV", away: String = "Testverein", group: Int = 3) throws -> OLGame {
        let object: [String: Any] = ["matchID": 42, "matchDateTimeUTC": "2026-11-29T14:30:00Z", "matchIsFinished": finished,
            "team1": ["teamId": 100, "teamName": home], "team2": ["teamId": 200, "teamName": away],
            "group": ["groupName": "Achtelfinale", "groupOrderID": group], "matchResults": rows, "goals": goals]
        return try JSONDecoder().decode(OLGame.self, from: JSONSerialization.data(withJSONObject: object))
    }
    @MainActor
    func testBothCompetitionsRegistered() async {
        for cup in SBPokalCompetition.allCases {
            XCTAssertNotNil(LeagueCatalog.byID(cup.rawValue)); XCTAssertEqual(OpenLigaDBProvider.leagues[cup.rawValue], cup.shortcut)
            XCTAssertTrue(UserPreferencesManager.defaultLeagues.contains(cup.rawValue))
        }
    }
    func testCupHasNoLeagueTeamCount() { XCTAssertEqual(LeagueCatalog.expectedTeamCount("ger.dfb"), 0); XCTAssertEqual(LeagueCatalog.expectedTeamCount("ger.dfb.w"), 0) }
    func testNinetyMinuteWinner() throws {
        let g = try game([result("After90Minutes", 2, 1)])
        XCTAssertEqual(SBPokalLogic.resolve(g).winner, 100); XCTAssertTrue(g.asMatch(leagueID: "ger.dfb").isFinal)
    }
    func testNinetyMinuteDrawDoesNotDecideKnockoutGame() throws {
        let g = try game([result("After90Minutes", 1, 1)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertFalse(g.asMatch(leagueID: "ger.dfb").isFinal)
    }
    func testExtraTimeOverridesRegulation() throws {
        let g = try game([result("After90Minutes", 0, 0, order: 99), result("AfterExtraTime", 0, 1, order: 1, id: 4)])
        let r = SBPokalLogic.resolve(g)
        XCTAssertEqual(r.winner, 200); XCTAssertEqual(r.phase, .extra); XCTAssertEqual(r.score?.away, 1)
        XCTAssertEqual(g.asMatch(leagueID: "ger.dfb").gameClock, "n.V.")
    }
    func testPenaltiesOverrideExtraTimeAndOrder() throws {
        let g = try game([result("After90Minutes", 1, 1, order: 100), result("AfterExtraTime", 1, 1, order: 90, id: 4), result("AfterPenalties", 3, 5, order: 1, id: 5)])
        let r = SBPokalLogic.resolve(g), m = g.asMatch(leagueID: "ger.dfb")
        XCTAssertEqual(r.phase, .penalties); XCTAssertEqual(r.winner, 200); XCTAssertEqual(m.gameClock, "n.E.")
        XCTAssertEqual(m.homeScore, 3); XCTAssertEqual(m.awayScore, 5)
    }
    func testPenaltiesAreNotAddedToEarlierScore() throws {
        let g = try game([result("After90Minutes", 2, 2), result("AfterExtraTime", 2, 2, id: 4), result("AfterPenalties", 5, 6, id: 5)])
        XCTAssertEqual(g.asMatch(leagueID: "ger.dfb").homeScore, 5); XCTAssertEqual(g.asMatch(leagueID: "ger.dfb").awayScore, 6)
    }
    func testKindWinsOverNumericID() throws {
        let g = try game([result("AfterPenalties", 4, 3, id: 2)])
        XCTAssertEqual(SBPokalLogic.resolve(g).phase, .penalties); XCTAssertEqual(SBPokalLogic.resolve(g).winner, 100)
    }
    func testHalfTimeKindIsNotPenaltyDespiteID() throws {
        let g = try game([result("HalfTime", 4, 3, id: 5)])
        XCTAssertEqual(SBPokalLogic.resolve(g).phase, .half); XCTAssertNil(SBPokalLogic.resolve(g).winner)
    }
    func testExplicitUnknownKindDoesNotFallBackToID() throws {
        let g = try game([result("Unknown", 4, 3, id: 5)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertFalse(g.asMatch(leagueID: "ger.dfb").isFinal)
    }
    func testLegacyAbsentKindStillSupportsExtraTime() throws {
        let g = try game([result(nil, 0, 0), result(nil, 2, 1, id: 4)])
        XCTAssertEqual(SBPokalLogic.resolve(g).phase, .extra); XCTAssertEqual(SBPokalLogic.resolve(g).winner, 100)
    }
    func testUnfinishedPenaltyResultDoesNotCertifyWinner() throws {
        let g = try game([result("AfterPenalties", 4, 3, id: 5)], finished: false)
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertFalse(g.asMatch(leagueID: "ger.dfb", now: .distantFuture).isFinal)
    }
    func testMissingResultDoesNotInventZeroZero() throws {
        let m = try game().asMatch(leagueID: "ger.dfb", now: .distantFuture)
        XCTAssertFalse(m.hasReportedScore); XCTAssertFalse(m.isFinal)
    }
    func testFuturePlaceholderScoreIsHidden() throws {
        let m = try game([result("After90Minutes", 0, 0)], finished: false).asMatch(leagueID: "ger.dfb", now: .distantPast)
        XCTAssertEqual(m.status, "pre"); XCTAssertFalse(m.hasReportedScore)
    }
    func testGoalLogAloneDoesNotProveWinner() throws {
        let g = try game(goals: [["goalID": 1, "scoreTeam1": 1, "scoreTeam2": 0, "matchMinute": 120]])
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertFalse(g.asMatch(leagueID: "ger.dfb").isFinal)
    }
    func testConflictingHighestResultsRejected() throws {
        let g = try game([result("AfterPenalties", 4, 3, id: 5), result("AfterPenalties", 3, 4, id: 5)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertNil(SBPokalLogic.resolve(g).score)
    }
    func testNegativeScoreRejected() throws {
        let g = try game([result("After90Minutes", -1, 0)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertNil(SBPokalLogic.resolve(g).score)
    }
    func testUnknownAdditionalPhasePreventsClaimOfWinner() throws {
        let g = try game([result("After90Minutes", 1, 0), result("NewKind", 0, 1, order: 3)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner)
    }
    func testNonDrawBeforeExtraTimeIsFlagged() throws {
        let g = try game([result("After90Minutes", 2, 1), result("AfterExtraTime", 2, 2, id: 4)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner); XCTAssertNotNil(SBPokalLogic.resolve(g).problem)
    }
    func testNonDrawBeforePenaltiesIsFlagged() throws {
        let g = try game([result("AfterExtraTime", 2, 1, id: 4), result("AfterPenalties", 4, 3, id: 5)])
        XCTAssertNil(SBPokalLogic.resolve(g).winner)
    }
    func testStageRetained() throws { XCTAssertEqual(try game().asMatch(leagueID: "ger.dfb").stage, "Achtelfinale") }
    func testWomenNamesStayDistinct() throws {
        let m = try game().asMatch(leagueID: "ger.dfb.w")
        XCTAssertEqual(m.homeTeam, FrauenBundesliga.hsvName); XCTAssertNotEqual(m.homeTeam, "Hamburger SV")
    }
    func testNoHSVDoesNotHideCompetition() throws {
        let g = try game(home: "Team A", away: "Team B")
        XCTAssertEqual(SBPokalLogic.games([g], competition: .men).count, 1)
        XCTAssertTrue(SBPokalLogic.games([g], hsvOnly: true, competition: .men).isEmpty)
    }
    func testRoundFilterDoesNotFallBackToOtherRound() throws { XCTAssertTrue(SBPokalLogic.games([try game()], round: 99, competition: .men).isEmpty) }
    func testKnockoutDetailHasNoStandingsOrLeagueForm() throws {
        let d = SBPokalLogic.detail(try game([result("After90Minutes", 1, 0)]), competition: .men, stale: false)
        XCTAssertTrue(d.standings.isEmpty); XCTAssertTrue(d.form.isEmpty)
    }
    func testUpcomingCupHSVIsEligibleForAutomaticNotch() throws {
        let m = try game(finished: false).asMatch(leagueID: "ger.dfb", now: .distantPast)
        XCTAssertTrue(SBPokalLogic.acceptsHSV(m, league: .men))
        XCTAssertFalse(SBPokalLogic.acceptsHSV(m, league: .women))
        XCTAssertNotNil(NotchHSVPolicy.choose(manual: nil, games: [m], league: .men, now: .distantPast))
    }
    func testOtherCupTeamsDoNotReplaceHSVAutomatically() throws {
        let m = try game(finished: false, home: "Team A", away: "Team B").asMatch(leagueID: "ger.dfb", now: .distantPast)
        XCTAssertNil(NotchHSVPolicy.choose(manual: nil, games: [m], league: .men, now: .distantPast))
    }
    func testExplicitManualOtherCupGameRemainsPossible() throws {
        let m = try game(finished: false, home: "Team A", away: "Team B").asMatch(leagueID: "ger.dfb", now: .distantPast)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: m, games: [m], league: .men, now: .distantPast)?.matchID, m.matchID)
    }
    func testMensCupIsNotWomensCup() { XCTAssertNotEqual(SBPokalCompetition.men.rawValue, SBPokalCompetition.women.rawValue) }
    func testBundesligaDrawStillIsFinal() throws { XCTAssertTrue(try game([result("After90Minutes", 1, 1)]).asMatch(leagueID: "ger.1").isFinal) }
    func testStaleCupMatchLabelled() throws { XCTAssertTrue(try game([result("After90Minutes", 1, 0)]).asMatch(leagueID: "ger.dfb", stale: true).detail.contains("gespeicherte Daten")) }
}
