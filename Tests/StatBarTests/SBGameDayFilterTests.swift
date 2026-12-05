import Foundation
import XCTest
@testable import StatBar

final class SBGameDayFilterTests: XCTestCase {
    private var berlin: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return result
    }
    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
    private var today: Date { date("2026-12-04T12:00:00Z") }
    private func game(_ id: Int = 1, at kickoff: Date? = nil, league: String = "ger.1", status: String = "pre", name: String = "Heim") -> Match {
        Match(sport: .soccer, league: league, homeTeam: name, awayTeam: "Gast",
              homeScore: 0, awayScore: 0, status: status, gameClock: "", detail: "",
              homeLogo: nil, awayLogo: nil, kickoff: kickoff, gameURL: nil,
              homeColor: nil, awayColor: nil, espnEventID: "oldb:\(id)",
              homeTeamID: nil, awayTeamID: nil, stage: nil)
    }
    private func filtered(_ games: [Match], day: Date? = nil, league: String? = nil, query: String = "", period: SBUnifiedPeriod = .today) -> [Match] {
        SBUnifiedLogic.filtered(games, leagueID: league, period: period, query: query, now: today, calendar: berlin, day: day)
    }
    func testMissingDateIsNotAssignedToToday() { XCTAssertFalse(SBGameDayFilter.contains(nil, on: today, calendar: berlin)) }
    func testSameDayIncluded() { XCTAssertTrue(SBGameDayFilter.contains(today, on: today, calendar: berlin)) }
    func testPreviousDayExcluded() { XCTAssertFalse(SBGameDayFilter.contains(date("2026-12-03T12:00:00Z"), on: today, calendar: berlin)) }
    func testLocalMidnightIncluded() { XCTAssertTrue(SBGameDayFilter.contains(date("2026-12-03T23:00:00Z"), on: today, calendar: berlin)) }
    func testNextLocalMidnightExcluded() { XCTAssertFalse(SBGameDayFilter.contains(date("2026-12-04T23:00:00Z"), on: today, calendar: berlin)) }
    func testBeforeLocalMidnightExcluded() { XCTAssertFalse(SBGameDayFilter.contains(date("2026-12-03T22:59:59Z"), on: today, calendar: berlin)) }
    func testSpringDayHas23Hours() throws {
        let interval = try XCTUnwrap(SBGameDayFilter.interval(on: date("2026-03-29T12:00:00Z"), calendar: berlin))
        XCTAssertEqual(interval.duration, 23 * 3600, accuracy: 0.1)
    }
    func testAutumnDayHas25Hours() throws {
        let interval = try XCTUnwrap(SBGameDayFilter.interval(on: date("2026-10-25T12:00:00Z"), calendar: berlin))
        XCTAssertEqual(interval.duration, 25 * 3600, accuracy: 0.1)
    }
    func testShiftKeepsNextLocalCalendarDayAcrossDST() {
        let shifted = SBGameDayFilter.shifted(date("2026-03-28T12:00:00Z"), by: 1, calendar: berlin)
        XCTAssertEqual(berlin.component(.day, from: shifted), 29)
        XCTAssertEqual(berlin.component(.hour, from: shifted), 13)
    }
    func testAllFiveCompetitionsIncluded() {
        let games = ["ger.1", "ger.2", "ger.1.w", "ger.dfb", "ger.dfb.w"].enumerated().map { game($0.offset + 1, at: today, league: $0.element) }
        XCTAssertEqual(filtered(games).count, 5)
    }
    func testFinishedGamesRemainInDayView() { XCTAssertEqual(filtered([game(at: today, status: "final"), game(2, at: today)]).count, 2) }
    func testIndividualCompetitionStillFilters() { XCTAssertEqual(filtered([game(at: today),game(2,at: today,league:"ger.2")],league:"ger.2").count,1) }
    func testSearchStillIntersectsDay() { XCTAssertEqual(filtered([game(at:today,name:"Hamburger SV"),game(2,at:today)],query:"Hamburger").count,1) }
    func testExplicitDateOverridesToday() {
        let tomorrow = date("2026-12-05T12:00:00Z")
        XCTAssertEqual(filtered([game(at:today),game(2,at:tomorrow)],day:tomorrow).map(\.matchID),["oldb:2"])
    }
    func testOmittedDateRetainsExistingTodayBehavior() { XCTAssertEqual(filtered([game(at:today)]).count,1) }
    func testDayViewSortsChronologically() {
        XCTAssertEqual(filtered([game(1,at:date("2026-12-04T19:00:00Z")),game(2,at:date("2026-12-04T14:00:00Z"))]).map(\.matchID),["oldb:2","oldb:1"])
    }
    func testRowsDoNotCollideAcrossCompetitions() {
        XCTAssertNotEqual(SBGameDayEntry(match:game(at:today)).id,SBGameDayEntry(match:game(at:today,league:"ger.2")).id)
    }
    func testFilteringDoesNotChangeSource() { let input=[game(at:today),game(2)];let original=input;_ = filtered(input);XCTAssertEqual(input,original) }
    func testOtherPeriodsIgnoreSelectedDay() {
        XCTAssertEqual(filtered([game(at:today),game(2,at:date("2026-12-05T12:00:00Z"))],day:today,period:.all).count,2)
    }
    func testDeviceTimezoneChangesAssignment() {
        var newYork = Calendar(identifier:.gregorian);newYork.timeZone=TimeZone(identifier:"America/New_York")!
        let kickoff=date("2026-12-05T04:30:00Z")
        XCTAssertTrue(SBGameDayFilter.contains(kickoff,on:today,calendar:newYork))
        XCTAssertFalse(SBGameDayFilter.contains(kickoff,on:today,calendar:berlin))
    }
}
