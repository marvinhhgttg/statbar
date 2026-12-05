import XCTest
@testable import StatBar

final class OpenLigaFeatureTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func game(_ id: Int = 42, minutesAgo: Int = 60, home: Int = 1, away: Int = 2,
                      homeScore: Int? = 1, awayScore: Int? = 0, finished: Bool = true) throws -> OLGame {
        let date = now.addingTimeInterval(-Double(minutesAgo) * 60)
        let names = [1: "Hamburger SV", 2: "FC Bayern München", 3: "Team Drei", 4: "Team Vier"]
        var results: [[String: Int]] = []
        if let homeScore, let awayScore {
            results = [["pointsTeam1": homeScore, "pointsTeam2": awayScore, "resultTypeID": 2]]
        }
        let object: [String: Any] = [
            "matchID": id, "matchDateTimeUTC": ISO8601DateFormatter().string(from: date),
            "matchIsFinished": finished,
            "team1": ["teamId": home, "teamName": names[home] ?? "Team \(home)"],
            "team2": ["teamId": away, "teamName": names[away] ?? "Team \(away)"],
            "matchResults": results, "goals": []
        ]
        return try JSONDecoder().decode(OLGame.self, from: JSONSerialization.data(withJSONObject: object))
    }
    private func match(_ game: OLGame) -> Match { game.asMatch(leagueID: "ger.1", now: now) }

    func testFormUsesFiveMostRecentFinishedGames() throws {
        let games = try (1...7).map { try game($0, minutesAgo: $0 * 60) }
        let form = OpenLigaFeatures.form(teamID: 1, name: "HSV", before: now, excluding: 99, games: Array(games.reversed()))
        XCTAssertEqual(form.results.map(\.id), ["oldb:1", "oldb:2", "oldb:3", "oldb:4", "oldb:5"])
    }
    func testFormSkipsUnfinishedMissingScoresAndOtherTeams() throws {
        let games = [try game(1, finished: false), try game(2, homeScore: nil, awayScore: nil),
                     try game(3, home: 3, away: 4)]
        XCTAssertTrue(OpenLigaFeatures.form(teamID: 1, name: "HSV", before: now, excluding: 99, games: games).results.isEmpty)
    }
    func testFormExcludesCurrentAndLaterGames() throws {
        let games = [try game(1, minutesAgo: 120), try game(2, minutesAgo: 30), try game(3, minutesAgo: -30)]
        let form = OpenLigaFeatures.form(teamID: 1, name: "HSV", before: now.addingTimeInterval(-3600), excluding: 1, games: games)
        XCTAssertTrue(form.results.isEmpty)
    }
    func testAwayPerspectiveAndDraw() throws {
        XCTAssertEqual(OpenLigaFeatures.outcome(try game(home: 2, away: 1, homeScore: 0, awayScore: 2), for: 1), .win)
        XCTAssertEqual(OpenLigaFeatures.outcome(try game(home: 2, away: 1, homeScore: 2, awayScore: 0), for: 1), .loss)
        XCTAssertEqual(OpenLigaFeatures.outcome(try game(homeScore: 2, awayScore: 2), for: 1), .draw)
    }
    func testMissingResultIsNeverZeroZeroDraw() throws {
        XCTAssertEqual(OpenLigaFeatures.outcome(try game(homeScore: nil, awayScore: nil), for: 1), .unknown)
    }
    func testHeadToHeadIncludesReversedVenueButNoOtherOpponent() throws {
        let games = [try game(1, home: 2, away: 1, homeScore: 2, awayScore: 0),
                     try game(2, home: 1, away: 3), try game(3, minutesAgo: -20)]
        let meetings = OpenLigaFeatures.headToHead(homeID: 1, awayID: 2, before: now, excluding: 99, games: games)
        XCTAssertEqual(meetings.map(\.id), ["oldb:1"])
        XCTAssertEqual(meetings.first?.outcome, .loss)
    }
    func testBothTableTeamsAreHighlightedByExactAlias() {
        let rows = ["Hamburger SV", "FC Bayern München", "SV Werder Bremen"].enumerated().map { index, team in
            StandingsRow(rank: String(index + 1), team: team, played: "10", record: "5-3-2", goalDiff: "+4", points: "18", isMatchTeam: false)
        }
        let highlighted = OpenLigaFeatures.highlight(rows, teams: ["Hamburg SV", "Bayern Munich"])
        XCTAssertEqual(highlighted.map(\.isMatchTeam), [true, true, false])
    }
    func testReminderInsideFiveMinuteWindow() throws {
        XCTAssertTrue(OpenLigaFeatures.shouldRemind(match(try game(minutesAgo: -5, homeScore: nil, awayScore: nil, finished: false)), now: now))
        XCTAssertFalse(OpenLigaFeatures.shouldRemind(match(try game(minutesAgo: -6, homeScore: nil, awayScore: nil, finished: false)), now: now))
    }
    func testReminderNeverClaimsAlreadyStartedOrFinished() throws {
        XCTAssertFalse(OpenLigaFeatures.shouldRemind(match(try game(minutesAgo: 0, homeScore: nil, awayScore: nil, finished: false)), now: now))
        XCTAssertFalse(OpenLigaFeatures.shouldRemind(match(try game(minutesAgo: 1, finished: false)), now: now))
        XCTAssertFalse(OpenLigaFeatures.shouldRemind(match(try game()), now: now))
    }
    func testFirstNonzeroReportCanNotify() throws {
        let previous = match(try game(homeScore: nil, awayScore: nil, finished: false))
        let current = match(try game(homeScore: 1, awayScore: 0, finished: false))
        XCTAssertTrue(OpenLigaFeatures.shouldNotifyScore(previous: previous, current: current))
    }
    func testFirstZeroZeroReportDoesNotInventGoal() throws {
        let previous = match(try game(homeScore: nil, awayScore: nil, finished: false))
        let current = match(try game(homeScore: 0, awayScore: 0, finished: false))
        XCTAssertFalse(OpenLigaFeatures.shouldNotifyScore(previous: previous, current: current))
    }
    func testUnchangedScoreDoesNotNotify() throws {
        let current = match(try game(finished: false))
        XCTAssertFalse(OpenLigaFeatures.shouldNotifyScore(previous: current, current: current))
    }
    func testScoreCorrectionIsReportedAsChange() throws {
        let previous = match(try game(homeScore: 2, finished: false))
        let current = match(try game(homeScore: 1, finished: false))
        XCTAssertTrue(OpenLigaFeatures.shouldNotifyScore(previous: previous, current: current))
    }
    func testFinalDoesNotDuplicateScoreNotification() throws {
        XCTAssertFalse(OpenLigaFeatures.shouldNotifyScore(previous: match(try game(finished: false)), current: match(try game(homeScore: 2))))
    }
    func testStaleDataDoesNotTriggerScoreChange() throws {
        let previous = match(try game(homeScore: 0, finished: false))
        let current = try game(homeScore: 1, finished: false).asMatch(leagueID: "ger.1", now: now, stale: true)
        XCTAssertFalse(OpenLigaFeatures.shouldNotifyScore(previous: previous, current: current))
    }
    func testOtherMatchCannotTriggerScoreChange() throws {
        XCTAssertFalse(OpenLigaFeatures.shouldNotifyScore(previous: match(try game(1, finished: false)), current: match(try game(2, homeScore: 2, finished: false))))
    }
    func testCloseReportedScoreGetsFocusWithoutInventingLiveState() throws {
        let close = match(try game(1, homeScore: 1, awayScore: 0, finished: false))
        let wide = match(try game(2, homeScore: 4, awayScore: 0, finished: false))
        XCTAssertFalse(close.isLive)
        XCTAssertGreaterThan(MatchFocus.score(close, followedTeams: [], now: now), MatchFocus.score(wide, followedTeams: [], now: now))
    }
    func testOldUnconfirmedStatusDoesNotHideNextFixture() throws {
        let old = match(try game(1, minutesAgo: 300, homeScore: nil, awayScore: nil, finished: false))
        let next = match(try game(2, minutesAgo: -60, homeScore: nil, awayScore: nil, finished: false))
        XCTAssertEqual(MatchFocus.ranked([old, next], followedTeams: [], now: now).first?.matchID, next.matchID)
    }
    func testEqualUpcomingPriorityPicksSoonestKickoff() throws {
        let later = match(try game(1, minutesAgo: -120, homeScore: nil, awayScore: nil, finished: false))
        let sooner = match(try game(2, minutesAgo: -60, homeScore: nil, awayScore: nil, finished: false))
        XCTAssertEqual(MatchFocus.ranked([later, sooner], followedTeams: [], now: now).first?.matchID, sooner.matchID)
    }
    func testEqualFinalPriorityPicksNewestResult() throws {
        let older = match(try game(1, minutesAgo: 240))
        let newer = match(try game(2, minutesAgo: 120))
        XCTAssertEqual(MatchFocus.ranked([older, newer], followedTeams: [], now: now).first?.matchID, newer.matchID)
    }
    func testRefreshPresetsDoNotPromiseSubMinutePolling() {
        for speed in RefreshSpeed.allCases {
            XCTAssertGreaterThanOrEqual(speed.liveInterval, 60)
            XCTAssertGreaterThanOrEqual(speed.clutchInterval, 60)
        }
    }
}
