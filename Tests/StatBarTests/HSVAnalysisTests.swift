import XCTest
@testable import StatBar

final class HSVAnalysisTests: XCTestCase {
    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
    private var now: Date { date("2026-11-27T06:00:00Z") }
    private var table: [HSVTableTeam] {
        (1...18).map { rank in HSVTableTeam(name: rank == 13 ? "Hamburger SV" : "Team \(rank)",
            points: (18 - rank) * 3, played: 11, goalDifference: 18 - rank, rank: rank) }
    }
    private func game(home: String = "Hamburger SV", away: String = "Team 16", when: Date?, finished: Bool = false) -> HSVFixture {
        HSVFixture(id: 42, home: home, away: away, kickoff: when, finished: finished,
            homeScore: finished ? 1 : nil, awayScore: finished ? 1 : nil, round: 12, sourceUpdate: nil)
    }
    private func input(own: HSVFixture?, fixtures: [HSVFixture] = []) -> HSVAnalysisInput {
        HSVAnalysisInput(assembledAt: now, season: 2026, table: table, round: 12,
            fixtures: fixtures, ownGame: own, nextGame: own, hsvForm: [], opponentForm: [],
            hasWeekendGames: true, stale: false, lastScoreNetwork: nil, lastTableNetwork: nil)
    }
    func testBaselineGaps() throws {
        let value = try HSVAnalysisMath.projection(table: table, label: "Basis")
        XCTAssertEqual(value.hsvPoints, 15)
        XCTAssertEqual([value.gap16, value.gap17, value.gap18], [9, 12, 15])
    }
    func testFullTableRequired() { XCTAssertThrowsError(try HSVAnalysisMath.validate(Array(table.prefix(17)))) }
    func testDuplicateClubRejected() {
        var value = table
        value[17] = HSVTableTeam(name: "Team 17", points: 0, played: 11, goalDifference: 0, rank: 18)
        XCTAssertThrowsError(try HSVAnalysisMath.validate(value))
    }
    func testInconsistentRankPointsRejected() {
        var value = table
        value[17] = HSVTableTeam(name: "Team 18", points: 100, played: 11, goalDifference: 0, rank: 18)
        XCTAssertThrowsError(try HSVAnalysisMath.validate(value))
    }
    func testHSVWinAddsThreeNotOne() throws {
        let result = try HSVAnalysisMath.scenarios(input(own: game(when: now.addingTimeInterval(3600))))
        XCTAssertEqual(result.map(\.hsvPoints), [18, 16, 15])
    }
    func testOpponentGetsPointsToo() throws {
        let result = try HSVAnalysisMath.scenarios(input(own: game(when: now.addingTimeInterval(3600))))
        XCTAssertEqual(result.map(\.gap16), [12, 9, 6])
    }
    func testAwayHSVScenariosAreNotReversed() throws {
        let result = try HSVAnalysisMath.scenarios(input(own: game(home: "Team 16", away: "Hamburger SV", when: now.addingTimeInterval(3600))))
        XCTAssertEqual(result.map(\.hsvPoints), [18, 16, 15])
    }
    func testNoScenarioForPastUnconfirmedGame() throws {
        XCTAssertTrue(try HSVAnalysisMath.scenarios(input(own: game(when: now.addingTimeInterval(-60)))).isEmpty)
    }
    func testNoScenarioForMissingDate() throws { XCTAssertTrue(try HSVAnalysisMath.scenarios(input(own: game(when: nil))).isEmpty) }
    func testNoScenarioForFinishedGame() throws {
        XCTAssertTrue(try HSVAnalysisMath.scenarios(input(own: game(when: now.addingTimeInterval(3600), finished: true))).isEmpty)
    }
    func testRankTiesAreRanges() throws {
        let result = try HSVAnalysisMath.scenarios(input(own: game(when: now.addingTimeInterval(3600))))
        XCTAssertLessThan(result[0].bestRank, result[0].worstRank)
    }
    func testWishesPrioritizePlace16() throws {
        let other = game(home: "Team 16", away: "Team 18", when: now.addingTimeInterval(3600))
        XCTAssertEqual(try HSVAnalysisMath.wishes(input(own: nil, fixtures: [other])).first?.preferred, ["Auswärtssieg"])
    }
    func testIrrelevantMatchHasNoInventedPreference() throws {
        let other = game(home: "Team 1", away: "Team 2", when: now.addingTimeInterval(3600))
        XCTAssertEqual(try HSVAnalysisMath.wishes(input(own: nil, fixtures: [other])).first?.preferred.count, 3)
    }
    func testUnknownOrFinishedMatchesNotDoubleCounted() throws {
        let past = game(home: "Team 16", away: "Team 18", when: now.addingTimeInterval(-60))
        XCTAssertTrue(try HSVAnalysisMath.wishes(input(own: nil, fixtures: [past])).isEmpty)
    }
    func testPriorityIsLexicographicNotSum() {
        XCTAssertTrue(HSVAnalysisMath.better([2, 0, 0, -18, -18], than: [1, 50, 50, -1, -1]))
    }
    func testFridaySevenBerlinIsDue() {
        XCTAssertTrue(HSVSchedule.due(now: now, config: HSVAnalysisConfiguration(), completed: nil))
    }
    func testBeforeSevenBerlinNotDue() {
        XCTAssertFalse(HSVSchedule.due(now: date("2026-11-27T05:59:00Z"), config: HSVAnalysisConfiguration(), completed: nil))
    }
    func testMondayNotScheduledByDefault() {
        XCTAssertFalse(HSVSchedule.due(now: date("2026-11-30T10:00:00Z"), config: HSVAnalysisConfiguration(), completed: nil))
    }
    func testCompletedDayNotRepeated() {
        XCTAssertFalse(HSVSchedule.due(now: now, config: HSVAnalysisConfiguration(), completed: "2026-11-27"))
    }
    func testLateWakeSameDayIsDue() {
        XCTAssertTrue(HSVSchedule.due(now: date("2026-11-29T16:00:00Z"), config: HSVAnalysisConfiguration(), completed: nil))
    }
    func testDisabledScheduleDoesNothing() {
        var config = HSVAnalysisConfiguration(); config.automatic = false
        XCTAssertFalse(HSVSchedule.due(now: now, config: config, completed: nil))
    }
    func testSummerTimeSevenBerlinIsFiveUTC() {
        XCTAssertTrue(HSVSchedule.due(now: date("2026-03-29T05:00:00Z"), config: HSVAnalysisConfiguration(), completed: nil))
    }
    func testWeekendAcrossClockChangeIsNotFixed72Hours() {
        let interval = HSVSchedule.weekend(containing: date("2026-03-29T08:00:00Z"))
        XCTAssertEqual(interval.duration, 71 * 3600)
        XCTAssertEqual(HSVSchedule.dayKey(interval.start), "2026-03-27")
    }
    func testLocalhostV1IsNormalizedWithoutCloud() throws {
        let url = try HSVOllamaClient.endpoint("http://localhost:11434/v1")
        XCTAssertEqual(url.host, "127.0.0.1")
        XCTAssertEqual(url.path, "")
    }
    func testCloudAndLANEndpointsRejected() {
        XCTAssertThrowsError(try HSVOllamaClient.endpoint("https://ollama.com"))
        XCTAssertThrowsError(try HSVOllamaClient.endpoint("http://192.168.1.2:11434"))
        XCTAssertThrowsError(try HSVOllamaClient.endpoint("http://127.0.0.1.evil.test:11434"))
    }
    func testCredentialsAndUnknownPathsRejected() {
        XCTAssertThrowsError(try HSVOllamaClient.endpoint("http://user:pass@localhost:11434"))
        XCTAssertThrowsError(try HSVOllamaClient.endpoint("http://localhost:11434/unexpected"))
    }
    func testCloudModelAndEmbeddingAreNotCandidates() {
        XCTAssertFalse(HSVOllamaModel(name: "example-cloud", size: 2_000_000_000, remote_host: nil, remote_model: nil).localCandidate)
        XCTAssertFalse(HSVOllamaModel(name: "example-embed", size: 2_000_000_000, remote_host: nil, remote_model: nil).localCandidate)
        XCTAssertFalse(HSVOllamaModel(name: "example", size: 2_000_000_000, remote_host: "remote.invalid", remote_model: nil).localCandidate)
    }
    func testConfigurationPersistsAsJSON() throws {
        let config = HSVAnalysisConfiguration()
        XCTAssertEqual(try JSONDecoder().decode(HSVAnalysisConfiguration.self, from: JSONEncoder().encode(config)), config)
    }
}
