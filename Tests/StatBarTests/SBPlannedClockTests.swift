import Foundation
import XCTest
@testable import StatBar

final class SBPlannedClockTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func state(_ seconds: Double?, final: Bool = false, stale: Bool = false) -> SBPlannedClockState {
        SBPlannedClockLogic.state(kickoff: seconds.map { now.addingTimeInterval(-$0) }, finished: final, stale: stale, now: now)
    }
    func testUnknownDate() { XCTAssertEqual(state(nil),.unavailable) }
    func testFinishedWithoutDate() { XCTAssertEqual(state(nil,final:true),.finished) }
    func testFinishedWinsOverCachedFlag() { XCTAssertEqual(state(5000,final:true,stale:true),.finished) }
    func testStaleHasNoInventedElapsedTime() { XCTAssertEqual(state(1200,stale:true),.stale) }
    func testBeforeFiveMinutes() { XCTAssertEqual(state(-300),.before(5)) }
    func testBeforeSubMinuteRoundsUp() { XCTAssertEqual(state(-1),.before(1)) }
    func testBeforeNinetySecondsRoundsUp() { XCTAssertEqual(state(-90),.before(2)) }
    func testExactlyPlannedKickoff() { XCTAssertEqual(state(0),.since(0)) }
    func testUnderOneMinute() { XCTAssertEqual(state(59),.since(0)) }
    func testOneMinute() { XCTAssertEqual(state(60),.since(1)) }
    func testEighteenMinutes() { XCTAssertEqual(state(1080),.since(18)) }
    func testNoHalftimeInferred() { XCTAssertEqual(state(45*60),.since(45)) }
    func testNoPauseSubtracted() { XCTAssertEqual(state(60*60),.since(60)) }
    func testNoFullTimeInferred() { XCTAssertEqual(state(90*60),.since(90)) }
    func testNoExtraTimeInferred() { XCTAssertEqual(state(120*60),.since(120)) }
    func testFourHoursStillExplicitlyScheduled() { XCTAssertEqual(state(4*3600),.since(240)) }
    func testAfterWindowNotInventedFinished() { XCTAssertEqual(state(4*3600+1),.longAgo) }
    func testNoDayLongClock() { XCTAssertEqual(state(86400),.longAgo) }
    func testFarFutureShowsDate() { XCTAssertEqual(state(-21601),.scheduled(now.addingTimeInterval(21601))) }
    func testAtSixHoursShowsCountdown() { XCTAssertEqual(state(-21600),.before(360)) }
    func testNotchLabelsPlanExplicitly() { XCTAssertEqual(state(1080).notch,"PLAN+18m") }
    func testNotchNoUnknownClock() { XCTAssertNil(state(nil).notch) }
    func testNotchNoStaleClock() { XCTAssertNil(state(1200,stale:true).notch) }
    func testNotchNoClockAfterFinish() { XCTAssertNil(state(1200,final:true).notch) }
    func testNotchNoDayLongClock() { XCTAssertNil(state(86400).notch) }
    func testLabelDoesNotClaimMatchMinute() { XCTAssertEqual(state(1080).text,"18 Min. seit geplantem Anstoß") }
    func testKickoffReachedIsNotConfirmation() { XCTAssertTrue(state(0).text.contains("Beginn unbestätigt")) }
    func testElapsedIsNotMarkedLive() { XCTAssertFalse(state(3600).text.lowercased().contains("live")) }
    func testHelpExplainsLimits() { XCTAssertTrue(SBPlannedClockLogic.help.contains("keine bestätigte Spielminute"));XCTAssertTrue(SBPlannedClockLogic.help.contains("Halbzeit")) }
    func testInfiniteDateRejected() { XCTAssertEqual(SBPlannedClockLogic.state(kickoff: Date(timeIntervalSince1970: .infinity),finished:false,now:now),.unavailable) }
}
