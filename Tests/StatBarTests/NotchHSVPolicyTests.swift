import Foundation
import XCTest
@testable import StatBar

final class NotchHSVPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1800000000)
    private func match(_ id: Int, offset: TimeInterval?, status: String = "pre", league: String = "ger.1", home: String = "Hamburger SV", away: String = "FC Bayern München") -> Match {
        Match(sport: .soccer, league: league, homeTeam: home, awayTeam: away,
            homeScore: 0, awayScore: 0, status: status, gameClock: "", detail: "",
            homeLogo: nil, awayLogo: nil, kickoff: offset.map { now.addingTimeInterval($0) },
            gameURL: nil, homeColor: nil, awayColor: nil, espnEventID: "oldb:\(id)",
            homeTeamID: "1", awayTeamID: "2", stage: nil)
    }
    func testDaysAndHours() {
        let value = NotchHSVPolicy.countdown(until: now.addingTimeInterval(2 * 86400 + 3 * 3600), now: now)
        XCTAssertEqual(value?.text, "2T3h"); XCTAssertEqual(value?.unit, "in T:h")
    }
    func testHoursAndMinutes() {
        let value = NotchHSVPolicy.countdown(until: now.addingTimeInterval(2 * 3600 + 5 * 60), now: now)
        XCTAssertEqual(value?.text, "2:05"); XCTAssertEqual(value?.unit, "in h:m")
    }
    func testMinutesAndSeconds() {
        let value = NotchHSVPolicy.countdown(until: now.addingTimeInterval(65), now: now)
        XCTAssertEqual(value?.text, "01:05"); XCTAssertEqual(value?.unit, "in m:s")
    }
    func testNoNegativeCountdown() {
        XCTAssertNil(NotchHSVPolicy.countdown(until: now.addingTimeInterval(-1), now: now))
        XCTAssertNil(NotchHSVPolicy.countdown(until: now, now: now))
    }
    func testNoUnknownOrFinalCountdown() {
        XCTAssertNil(NotchHSVPolicy.countdown(until: nil, now: now))
        XCTAssertNil(NotchHSVPolicy.countdown(until: now.addingTimeInterval(3600), final: true, now: now))
    }
    func testLastFractionalSecondIsNotZeroEarly() {
        XCTAssertEqual(NotchHSVPolicy.countdown(until: now.addingTimeInterval(0.1), now: now)?.text, "00:01")
    }
    func testEarliestHSVGameWins() {
        let early = match(1, offset: 3600), later = match(2, offset: 7200)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: nil, games: [later, early], league: .men, now: now)?.matchID, early.matchID)
    }
    func testFinalDoesNotRemainInsteadOfNext() {
        let final = match(1, offset: -3600, status: "final"), next = match(2, offset: 86400)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: nil, games: [final, next], league: .men, now: now)?.matchID, next.matchID)
    }
    func testExplicitOtherGameWinsUntilReset() {
        let hsv = match(1, offset: 3600), other = match(2, offset: 7200, home: "Verein A", away: "Verein B")
        XCTAssertEqual(NotchHSVPolicy.choose(manual: other, games: [hsv], league: .men, now: now)?.matchID, other.matchID)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: nil, games: [hsv, other], league: .men, now: now)?.matchID, hsv.matchID)
    }
    func testNoAutomaticUnrelatedFallback() {
        XCTAssertNil(NotchHSVPolicy.choose(manual: nil, games: [match(2, offset: 3600, home: "Verein A", away: "Verein B")], league: .men, now: now))
    }
    func testDueFixtureRemainsWithoutClaimingLive() {
        let due = match(1, offset: -60), next = match(2, offset: 86400)
        let selected = NotchHSVPolicy.choose(manual: nil, games: [next, due], league: .men, now: now)
        XCTAssertEqual(selected?.matchID, due.matchID); XCTAssertFalse(selected?.isLive ?? true)
    }
    func testOldUnfinishedFixtureDoesNotBlockForever() {
        let old = match(1, offset: -86400), next = match(2, offset: 86400)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: nil, games: [old, next], league: .men, now: now)?.matchID, next.matchID)
    }
    func testWomenAreKeptSeparate() {
        let men = match(1, offset: 3600)
        let women = match(2, offset: 7200, league: "ger.1.w", home: FrauenBundesliga.hsvName)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: nil, games: [men, women], league: .women, now: now)?.matchID, women.matchID)
    }
    func testUnknownDateIsNotGivenFakeCountdown() {
        let unknown = match(1, offset: nil)
        XCTAssertEqual(NotchHSVPolicy.choose(manual: nil, games: [unknown], league: .men, now: now)?.matchID, unknown.matchID)
        XCTAssertNil(NotchHSVPolicy.countdown(until: unknown.kickoff, now: now))
    }
}
