import XCTest
@testable import StatBar

final class OpenLigaDBTests: XCTestCase {
    private func game(finished: Bool, results: String = "[]", goals: String = "[]", kickoff: String = "2026-11-29T14:30:00Z") throws -> OLGame {
        let json = """
        {"matchID":42,"matchDateTimeUTC":"\(kickoff)","matchIsFinished":\(finished),
         "team1":{"teamId":100,"teamName":"Hamburger SV","shortName":"HSV"},
         "team2":{"teamId":40,"teamName":"FC Bayern München","shortName":"Bayern"},
         "matchResults":\(results),"goals":\(goals)}
        """
        return try JSONDecoder().decode(OLGame.self, from: Data(json.utf8))
    }
    func testKickoffAloneDoesNotCreateLiveStatus() throws {
        let game = try game(finished: false)
        let now = try XCTUnwrap(OpenLigaDBProvider.parseUTC("2026-11-29T15:00:00Z"))
        let match = game.asMatch(leagueID: "ger.1", now: now)
        XCTAssertEqual(match.status, "unknown")
        XCTAssertFalse(match.isLive)
        XCTAssertFalse(match.hasReportedScore)
        XCTAssertTrue(match.detail.contains("nicht bestätigt"))
    }
    func testGoalIsReportedScoreNotRunningClock() throws {
        let game = try game(finished: false, goals: """
        [{"goalID":1,"scoreTeam1":1,"scoreTeam2":0,"matchMinute":21,"goalGetterName":"Test"}]
        """)
        let match = game.asMatch(leagueID: "ger.1", now: Date.distantFuture)
        XCTAssertEqual(match.status, "reported")
        XCTAssertEqual(match.homeScore, 1)
        XCTAssertFalse(match.isLive)
        XCTAssertTrue(match.hasReportedScore)
        XCTAssertEqual(match.gameClock, "Stand")
        XCTAssertEqual(match.matchID, "oldb:42")
    }
    func testFinalPrefersFullTimeResultOverHalfTimeAndGoalLog() throws {
        let game = try game(finished: true, results: """
        [{"pointsTeam1":1,"pointsTeam2":0,"resultOrderID":1,"resultTypeID":1},
         {"pointsTeam1":2,"pointsTeam2":2,"resultOrderID":2,"resultTypeID":2}]
        """, goals: """
        [{"goalID":1,"scoreTeam1":1,"scoreTeam2":0,"matchMinute":21}]
        """)
        let match = game.asMatch(leagueID: "ger.1")
        XCTAssertTrue(match.isFinal)
        XCTAssertEqual(match.homeScore, 2)
        XCTAssertEqual(match.awayScore, 2)
    }
    func testUpcomingDoesNotShowPlaceholderZeroScore() throws {
        let match = try game(finished: false).asMatch(leagueID: "ger.1", now: Date.distantPast)
        XCTAssertEqual(match.status, "pre")
        XCTAssertFalse(match.hasReportedScore)
    }
    func testProviderIDsAreNotESPNIDs() throws {
        let match = try game(finished: true).asMatch(leagueID: "ger.1")
        XCTAssertEqual(match.homeTeamID, "100")
        XCTAssertEqual(match.awayTeamID, "40")
        XCTAssertEqual(match.espnEventID, "oldb:42")
        XCTAssertNil(match.gameURL)
    }
    func testExactIdentityDoesNotConfuseGenericClubWords() {
        XCTAssertTrue(OpenLigaIdentity.same("Hamburg SV", "Hamburger SV"))
        XCTAssertTrue(OpenLigaIdentity.same("Bayern Munich", "FC Bayern München"))
        XCTAssertFalse(OpenLigaIdentity.same("FC Bayern München", "1. FC Köln"))
        XCTAssertFalse(OpenLigaIdentity.same("Borussia Dortmund", "Borussia Mönchengladbach"))
    }
    func testNoESPNLogoFallback() {
        XCTAssertNil(OpenLigaIdentity.safeLogo("https://a.espncdn.com/i/teamlogos/127.png"))
        XCTAssertNil(OpenLigaIdentity.safeLogo("http://example.org/logo.png"))
        XCTAssertNotNil(OpenLigaIdentity.safeLogo("https://upload.wikimedia.org/logo.svg"))
    }
    func testSeasonChangesInJuly() throws {
        XCTAssertEqual(OpenLigaDBProvider.season(at: try XCTUnwrap(OpenLigaDBProvider.parseUTC("2026-06-15T12:00:00Z"))), 2025)
        XCTAssertEqual(OpenLigaDBProvider.season(at: try XCTUnwrap(OpenLigaDBProvider.parseUTC("2026-07-15T12:00:00Z"))), 2026)
    }
    func testMissingFinalScoreDoesNotInventZeroZero() throws {
        let match = try game(finished: true).asMatch(leagueID: "ger.1")
        XCTAssertFalse(match.isFinal)
        XCTAssertFalse(match.hasReportedScore)
        XCTAssertTrue(match.detail.contains("Endstand fehlt"))
    }
    func testStaleSnapshotIsLabelled() throws {
        let match = try game(finished: true).asMatch(leagueID: "ger.1", stale: true)
        XCTAssertTrue(match.detail.contains("gespeicherte Daten"))
    }
}
