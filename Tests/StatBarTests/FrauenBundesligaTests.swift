import XCTest
@testable import StatBar

final class FrauenBundesligaTests: XCTestCase {
    private func rawTeam(_ id: Int = 1, name: String = "Hamburger SV") -> OLTeam {
        OLTeam(teamId: id, teamName: name, shortName: "HSV", teamIconUrl: "https://example.org/hsv.png")
    }
    private func rawGame() -> OLGame {
        OLGame(matchID: 999001, matchDateTimeUTC: "2026-12-12T13:00:00Z", matchIsFinished: false,
            lastUpdateDateTime: nil, group: OLGroup(groupName: "12. Spieltag", groupOrderID: 12),
            team1: rawTeam(), team2: rawTeam(2, name: "TSG Hoffenheim"), matchResults: nil,
            goals: nil, location: nil, numberOfViewers: nil)
    }
    private func rows(_ count: Int) -> [StandingsRow] {
        (1...count).map { n in
            StandingsRow(rank: String(n), team: "Club \(n) (Frauen)", played: "0", record: "0-0-0",
                goalDiff: "0", points: "0", isMatchTeam: false)
        }
    }
    func testLeagueIsAvailableSeparately() { XCTAssertEqual(LeagueCatalog.byID(FrauenBundesliga.leagueID)?.displayName, "Frauen-Bundesliga") }
    func testWomenExpectedCountFourteen() { XCTAssertEqual(LeagueCatalog.expectedTeamCount(FrauenBundesliga.leagueID), 14) }
    func testMenExpectedCountRemainsEighteen() { XCTAssertEqual(LeagueCatalog.expectedTeamCount("ger.1"), 18); XCTAssertEqual(LeagueCatalog.expectedTeamCount("ger.2"), 18) }
    func testSourceShortcut() { XCTAssertEqual(FrauenBundesliga.shortcut, "ffb1") }
    func testMaleDefaultLeagueUnchanged() { XCTAssertEqual(LeagueCatalog.defaultLeagueID, "ger.1") }
    func testLabelIdentifiesHSVWomen() { XCTAssertEqual(FrauenBundesliga.label("Hamburger SV"), FrauenBundesliga.hsvName) }
    func testHSVWomenAlias() { XCTAssertEqual(FrauenBundesliga.label("HSV Frauen"), FrauenBundesliga.hsvName) }
    func testLabelIsIdempotent() { XCTAssertEqual(FrauenBundesliga.label(FrauenBundesliga.hsvName), FrauenBundesliga.hsvName) }
    func testMaleNormalizationUnchanged() { XCTAssertEqual(FrauenBundesliga.normalize(rawTeam(), leagueID: "ger.1").teamName, "Hamburger SV") }
    func testWomenNormalizationPreservesIDAndLogo() {
        let value = FrauenBundesliga.normalize(rawTeam(), leagueID: FrauenBundesliga.leagueID)
        XCTAssertEqual(value.teamId, 1); XCTAssertEqual(value.teamIconUrl, "https://example.org/hsv.png"); XCTAssertEqual(value.shortName, "HSV-F")
    }
    func testTeamShortLabelIsIdempotent() {
        let a = FrauenBundesliga.normalize(rawTeam(), leagueID: FrauenBundesliga.leagueID)
        XCTAssertEqual(FrauenBundesliga.normalize(a, leagueID: FrauenBundesliga.leagueID).shortName, "HSV-F")
    }
    func testGameTeamsBothNormalized() {
        let value = FrauenBundesliga.normalize(rawGame(), leagueID: FrauenBundesliga.leagueID)
        XCTAssertEqual(value.team1.teamName, FrauenBundesliga.hsvName); XCTAssertTrue(value.team2.teamName.hasSuffix(" (Frauen)"))
        XCTAssertEqual(value.matchID, 999001); XCTAssertFalse(value.matchIsFinished)
    }
    func testFavoritesHaveDistinctIdentity() {
        XCTAssertNotEqual(Team(sport: .soccer, name: "Hamburger SV").id, FrauenBundesliga.hsvTeam.id)
    }
    func testWomenFavoriteDoesNotMatchMaleGame() {
        let match = rawGame().asMatch(leagueID: "ger.1")
        XCTAssertFalse(MatchFocus.involvesFollowedTeam(match, followedTeams: [FrauenBundesliga.hsvTeam]))
    }
    func testMaleFavoriteDoesNotMatchWomenGame() {
        let match = FrauenBundesliga.normalize(rawGame(), leagueID: FrauenBundesliga.leagueID).asMatch(leagueID: FrauenBundesliga.leagueID)
        XCTAssertFalse(MatchFocus.involvesFollowedTeam(match, followedTeams: [Team(sport: .soccer, name: "Hamburger SV")]))
    }
    func testWomenFavoriteMatchesWomenGame() {
        let match = FrauenBundesliga.normalize(rawGame(), leagueID: FrauenBundesliga.leagueID).asMatch(leagueID: FrauenBundesliga.leagueID)
        XCTAssertTrue(MatchFocus.involvesFollowedTeam(match, followedTeams: [FrauenBundesliga.hsvTeam]))
    }
    func testFourteenRowsAcceptedOnlyWithFourteenTeamExpectation() {
        XCTAssertNotNil(TableExperienceMath.ranks(rows(14), expectedCount: 14))
        XCTAssertNil(TableExperienceMath.ranks(rows(14)))
    }
    func testPartialMenTableNotMistakenForWomen() { XCTAssertNil(TableExperienceMath.ranks(rows(14), expectedCount: LeagueCatalog.expectedTeamCount("ger.1"))) }
    func testIncompleteWomenTableRejected() { XCTAssertNil(TableExperienceMath.ranks(rows(13), expectedCount: 14)) }
    func testZeroExpectedTeamsRejectedSafely() { XCTAssertNil(TableExperienceMath.ranks([], expectedCount: 0)) }
    func testTableNormalizationPreservesNumbers() {
        let row = OLTableRow(teamInfoId: 1, teamName: "Hamburger SV", matches: 11, won: 2, draw: 3, lost: 6, goalDiff: 0, points: 9, goals: 20, opponentGoals: 20)
        let value = FrauenBundesliga.normalize(row, leagueID: FrauenBundesliga.leagueID)
        XCTAssertEqual(value.teamName, FrauenBundesliga.hsvName); XCTAssertEqual(value.matches, 11)
        XCTAssertEqual(value.points, 9); XCTAssertEqual(value.goals, 20)
    }
    func testGenericTableRendererAcceptsFourteenClubs() {
        let base = (1...14).map { id in
            OLTableRow(teamInfoId: id, teamName: "Club \(id) (Frauen)", matches: 0, won: 0, draw: 0, lost: 0,
                goalDiff: 0, points: 0, goals: 0, opponentGoals: 0)
        }
        XCTAssertEqual(ProvisionalLeagueTable.rows(base: base, games: [], now: Date(), fresh: true).count, 14)
    }
}
