import Foundation
import XCTest
@testable import StatBar

final class SBNotchPinQuickTests: XCTestCase {
    private func pin(_ id: Int, date: Double? = nil, league: String = "ger.1", status: String = "pre") -> PinnedGame {
        let match = Match(sport: .soccer, league: league, homeTeam: "Team \(id)", awayTeam: "Gegner",
            homeScore: 0, awayScore: 0, status: status, gameClock: "", detail: "",
            homeLogo: nil, awayLogo: nil, kickoff: date.map { Date(timeIntervalSince1970: $0) }, gameURL: nil,
            homeColor: nil, awayColor: nil, espnEventID: "oldb:\(id)", homeTeamID: nil, awayTeamID: nil, stage: nil)
        return PinnedGame(match: match, finishedSeenAt: nil)
    }
    func testDefaultModeIsAutomatic() { XCTAssertEqual(SBNotchPinQuickLogic.mode(rotating:false,manualID:nil),.automatic) }
    func testManualModeIdentifiesExactPin() { XCTAssertEqual(SBNotchPinQuickLogic.mode(rotating:false,manualID:"oldb:2"),.fixed("oldb:2")) }
    func testRotationModeExplicit() { XCTAssertEqual(SBNotchPinQuickLogic.mode(rotating:true,manualID:nil),.rotation) }
    func testRotationModeOverridesOldStoredManual() { XCTAssertEqual(SBNotchPinQuickLogic.mode(rotating:true,manualID:"oldb:1"),.rotation) }
    func testAllPinsAvailableRegardlessOfCompetition() { XCTAssertEqual(SBNotchPinQuickLogic.options([pin(1),pin(2,league:"ger.2"),pin(3,league:"ger.dfb")]).count,3) }
    func testMenuSortsChronologically() { XCTAssertEqual(SBNotchPinQuickLogic.options([pin(1,date:300),pin(2,date:100)]).map(\.id),["oldb:2","oldb:1"]) }
    func testUndatedPinsLast() { XCTAssertEqual(SBNotchPinQuickLogic.options([pin(1),pin(2,date:100)]).map(\.id),["oldb:2","oldb:1"]) }
    func testDistantFutureBeforeUnknown() { XCTAssertEqual(SBNotchPinQuickLogic.options([pin(1),pin(2,date:Date.distantFuture.timeIntervalSince1970)]).map(\.id),["oldb:2","oldb:1"]) }
    func testEqualDatesStable() { XCTAssertEqual(SBNotchPinQuickLogic.options([pin(2,date:100),pin(1,date:100)]).map(\.id),["oldb:2","oldb:1"]) }
    func testUnknownDatesStable() { XCTAssertEqual(SBNotchPinQuickLogic.options([pin(2),pin(1)]).map(\.id),["oldb:2","oldb:1"]) }
    func testExistingEnabledPinChoosable() { let p=pin(1);XCTAssertTrue(SBNotchPinQuickLogic.canChoose(p.match,pins:[p],enabled:["ger.1"])) }
    func testUnpinnedMatchNotChoosableAsPin() { XCTAssertFalse(SBNotchPinQuickLogic.canChoose(pin(1).match,pins:[pin(2)],enabled:["ger.1"])) }
    func testPausedCompetitionNotChoosable() { let p=pin(1);XCTAssertFalse(SBNotchPinQuickLogic.canChoose(p.match,pins:[p],enabled:["ger.2"])) }
    func testMismatchedLeagueNotChoosable() { XCTAssertFalse(SBNotchPinQuickLogic.canChoose(pin(1,league:"ger.2").match,pins:[pin(1)],enabled:["ger.1","ger.2"])) }
    func testNextMovesInMenuOrder() { XCTAssertEqual(SBNotchPinQuickLogic.next([pin(1,date:300),pin(2,date:100),pin(3,date:200)],current:"oldb:2",enabled:["ger.1"])?.matchID,"oldb:3") }
    func testNextWraps() { XCTAssertEqual(SBNotchPinQuickLogic.next([pin(1,date:100),pin(2,date:200)],current:"oldb:2",enabled:["ger.1"])?.matchID,"oldb:1") }
    func testNextSkipsPaused() { XCTAssertEqual(SBNotchPinQuickLogic.next([pin(1,date:100),pin(2,date:200,league:"ger.2"),pin(3,date:300)],current:"oldb:1",enabled:["ger.1"])?.matchID,"oldb:3") }
    func testEmptyNextIsNil() { XCTAssertNil(SBNotchPinQuickLogic.next([],current:nil,enabled:["ger.1"])) }
    func testUnknownCurrentStartsAtFirst() { XCTAssertEqual(SBNotchPinQuickLogic.next([pin(2,date:200),pin(1,date:100)],current:"missing",enabled:["ger.1"])?.matchID,"oldb:1") }
    func testOnlyPausedPinsReturnNil() { XCTAssertNil(SBNotchPinQuickLogic.next([pin(1)],current:nil,enabled:["ger.2"])) }
    func testOnePinNextReturnsItself() { XCTAssertEqual(SBNotchPinQuickLogic.next([pin(1)],current:"oldb:1",enabled:["ger.1"])?.matchID,"oldb:1") }
    func testOriginalPinOrderUnchanged() { let pins=[pin(1,date:200),pin(2,date:100)];let original=pins;_=SBNotchPinQuickLogic.options(pins);XCTAssertEqual(pins,original) }
    func testCompletedPinMayBeExplicitlySelected() { let p=pin(1,status:"final");XCTAssertTrue(SBNotchPinQuickLogic.canChoose(p.match,pins:[p],enabled:["ger.1"])) }
    func testWomenCupStillDistinct() { let pins=[pin(1,league:"ger.dfb"),pin(2,league:"ger.dfb.w")];XCTAssertTrue(SBNotchPinQuickLogic.canChoose(pins[1].match,pins:pins,enabled:["ger.dfb.w"])) }
}
