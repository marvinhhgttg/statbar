import Foundation
import XCTest
@testable import StatBar

final class SBPinChronologyTests: XCTestCase {
    private func pin(_ id: Int, _ seconds: Double?, league: String = "ger.1") -> PinnedGame {
        let match = Match(sport: .soccer, league: league, homeTeam: "Team \(id)", awayTeam: "Gegner",
            homeScore: 0, awayScore: 0, status: "pre", gameClock: "", detail: "",
            homeLogo: nil, awayLogo: nil, kickoff: seconds.map { Date(timeIntervalSince1970: $0) }, gameURL: nil,
            homeColor: nil, awayColor: nil, espnEventID: "oldb:\(id)", homeTeamID: nil, awayTeamID: nil, stage: nil)
        return PinnedGame(match: match, finishedSeenAt: nil)
    }
    private func ids(_ pins: [PinnedGame]) -> [String] { pins.map(\.id) }
    func testAscendingDatesRegardlessOfPinOrder() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,300),pin(2,100),pin(3,200)])),["oldb:2","oldb:3","oldb:1"])
    }
    func testTimeWithinSameDayAscending() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,74700),pin(2,64800)])),["oldb:2","oldb:1"])
    }
    func testTomorrowAfterToday() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,86400+64800),pin(2,74700)])),["oldb:2","oldb:1"])
    }
    func testOlderDatesAreNotMovedBehindFutureDates() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,100),pin(2,-100)])),["oldb:2","oldb:1"])
    }
    func testMissingKickoffLast() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,nil),pin(2,100)])),["oldb:2","oldb:1"])
    }
    func testMissingKickoffEvenAfterDistantFuture() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,nil),pin(2,Date.distantFuture.timeIntervalSince1970)])),["oldb:2","oldb:1"])
    }
    func testAllMissingDatesKeepPinOrder() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(2,nil),pin(1,nil)])),["oldb:2","oldb:1"])
    }
    func testEqualDatesKeepPinOrder() {
        XCTAssertEqual(ids(SBPinChronology.ordered([pin(2,100),pin(1,100)])),["oldb:2","oldb:1"])
    }
    func testEmptyList() { XCTAssertTrue(SBPinChronology.ordered([]).isEmpty) }
    func testSinglePin() { XCTAssertEqual(ids(SBPinChronology.ordered([pin(1,100)])),["oldb:1"]) }
    func testFilterBeforeSort() {
        let pins = [pin(1,300,league:"ger.2"),pin(2,50),pin(3,100,league:"ger.2")]
        XCTAssertEqual(ids(SBPinChronology.ordered(pins,leagueID:"ger.2")),["oldb:3","oldb:1"])
    }
    func testFilterBeforeFourItemLimit() {
        let pins = (1...4).map { pin($0,Double($0)) } + [pin(5,100,league:"ger.2")]
        XCTAssertEqual(ids(SBPinChronology.preview(pins,leagueID:"ger.2",limit:4)),["oldb:5"])
    }
    func testSortBeforeFourItemLimit() {
        let pins = (1...4).map { pin($0,Double(100+$0)) } + [pin(5,1)]
        XCTAssertEqual(ids(SBPinChronology.preview(pins,limit:4)),["oldb:5","oldb:1","oldb:2","oldb:3"])
    }
    func testNoLimitShowsAllMatches() {
        let pins = (1...9).map { pin($0,Double(10-$0)) }
        XCTAssertEqual(SBPinChronology.preview(pins,limit:nil).count,9)
    }
    func testZeroLimit() { XCTAssertTrue(SBPinChronology.preview([pin(1,1)],limit:0).isEmpty) }
    func testNegativeLimit() { XCTAssertTrue(SBPinChronology.preview([pin(1,1)],limit:-1).isEmpty) }
    func testFilterDoesNotFallBackToOtherLeagues() { XCTAssertTrue(SBPinChronology.ordered([pin(1,1)],leagueID:"ger.2").isEmpty) }
    func testWomenAndMenStaySeparate() {
        let pins = [pin(1,1,league:"ger.dfb"),pin(2,2,league:"ger.dfb.w")]
        XCTAssertEqual(ids(SBPinChronology.ordered(pins,leagueID:"ger.dfb.w")),["oldb:2"])
    }
    func testOriginalPinOrderNotMutated() {
        let pins = [pin(1,300),pin(2,100)]; let copy = pins
        _ = SBPinChronology.ordered(pins); XCTAssertEqual(pins,copy)
    }
    func testUnknownSavedCompetitionStillFilterable() {
        XCTAssertEqual(SBPinChronology.ordered([pin(1,1,league:"archive")],leagueID:"archive").count,1)
    }
    func testRepeatedSortStable() {
        let once = SBPinChronology.ordered([pin(1,2),pin(2,nil),pin(3,1),pin(4,1)])
        XCTAssertEqual(SBPinChronology.ordered(once),once)
    }
}
