import Foundation
import XCTest
@testable import StatBar

final class SBNotchEventFocusTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func match(_ id: Int = 1, home: Int = 0, away: Int = 0, status: String = "reported", offset: TimeInterval? = -3600, stale: Bool = false, league: String = "ger.1") -> Match {
        Match(sport: .soccer, league: league, homeTeam: "Team \(id)", awayTeam: "Gegner",
            homeScore: home, awayScore: away, status: status, gameClock: "", detail: stale ? "Abruf fehlgeschlagen, gespeicherte Daten" : "",
            homeLogo: nil, awayLogo: nil, kickoff: offset.map { now.addingTimeInterval($0) }, gameURL: nil,
            homeColor: nil, awayColor: nil, espnEventID: "oldb:\(id)", homeTeamID: nil, awayTeamID: nil, stage: nil)
    }
    private func item(_ id: Int, at: TimeInterval = 0, home: Int = 1, kind: SBNotchEventKind = .score) -> SBNotchEventItem {
        SBNotchEventItem(id:"event-\(id)-\(at)",match:match(id,home:home),kind:kind,received:now.addingTimeInterval(at))
    }
    func testThirtySecondDuration() { XCTAssertEqual(SBNotchEventQueue.duration,30) }
    func testFirstEventBecomesActive() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);XCTAssertEqual(q.active?.match.matchID,"oldb:1") }
    func testEventRemainsUntilDeadline() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.advance(now:now.addingTimeInterval(29));XCTAssertNotNil(q.active) }
    func testEventEndsAtDeadline() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.advance(now:now.addingTimeInterval(30));XCTAssertNil(q.active) }
    func testSecondGameWaits() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);XCTAssertEqual(q.active?.match.matchID,"oldb:1");XCTAssertEqual(q.waiting.first?.match.matchID,"oldb:2") }
    func testQueuedGameGetsThirtySeconds() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.advance(now:now.addingTimeInterval(30));XCTAssertEqual(q.active?.match.matchID,"oldb:2");XCTAssertEqual(q.until,now.addingTimeInterval(60)) }
    func testQueueIsFIFO() { var q=SBNotchEventQueue();for id in 1...3 {q.enqueue(item(id),now:now)};q.advance(now:now.addingTimeInterval(30));XCTAssertEqual(q.active?.match.matchID,"oldb:2");q.advance(now:now.addingTimeInterval(60));XCTAssertEqual(q.active?.match.matchID,"oldb:3") }
    func testWaitingGameCoalesces() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.enqueue(item(2,at:1,home:2),now:now.addingTimeInterval(1));XCTAssertEqual(q.waiting.count,1);XCTAssertEqual(q.waiting.first?.match.homeScore,2) }
    func testActiveGameRefreshes() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(1,at:2,home:2),now:now.addingTimeInterval(2));XCTAssertTrue(q.waiting.isEmpty);XCTAssertEqual(q.active?.match.homeScore,2);XCTAssertEqual(q.until,now.addingTimeInterval(32)) }
    func testWaitingGamesNotStarved() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.enqueue(item(1,at:20,home:2),now:now.addingTimeInterval(20));XCTAssertEqual(q.until,now.addingTimeInterval(30));q.advance(now:now.addingTimeInterval(30));XCTAssertEqual(q.active?.match.matchID,"oldb:2") }
    func testQueueBounded() { var q=SBNotchEventQueue();for id in 1...10 {q.enqueue(item(id),now:now)};XCTAssertEqual(q.waiting.count,5);XCTAssertEqual(q.active?.match.matchID,"oldb:1") }
    func testNoReplayAfterSleep() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.advance(now:now.addingTimeInterval(300));XCTAssertNil(q.active);XCTAssertTrue(q.waiting.isEmpty) }
    func testClearDiscardsAll() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.clear();XCTAssertNil(q.active);XCTAssertNil(q.until);XCTAssertTrue(q.waiting.isEmpty) }
    func testSkipMovesToNext() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.skip(now:now.addingTimeInterval(3));XCTAssertEqual(q.active?.match.matchID,"oldb:2");XCTAssertEqual(q.until,now.addingTimeInterval(33)) }
    func testRetainDropsOnlyExcluded() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.enqueue(item(2),now:now);q.retain {$0.matchID != "oldb:1"};q.advance(now:now);XCTAssertEqual(q.active?.match.matchID,"oldb:2") }
    func testIncomingScoreRefreshes() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.ingest([match(1,home:2)],now:now.addingTimeInterval(1));XCTAssertEqual(q.active?.match.homeScore,2) }
    func testFailureDropsEvent() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.ingest([match(1,home:1,stale:true)],now:now.addingTimeInterval(1));XCTAssertNil(q.active) }
    func testMissingScoreDropsEvent() { var q=SBNotchEventQueue();q.enqueue(item(1),now:now);q.ingest([match(1,status:"unknown")],now:now.addingTimeInterval(1));XCTAssertNil(q.active) }
    func testRetractionChangesGoalLabel() { var q=SBNotchEventQueue();q.enqueue(item(1,kind:.goal),now:now);q.ingest([match(1,home:0)],now:now.addingTimeInterval(1));XCTAssertEqual(q.active?.kind,.correction) }
    func testRetractedEndChangesLabel() { var q=SBNotchEventQueue();q.enqueue(SBNotchEventItem(id:"end",match:match(1,home:1,status:"final"),kind:.ended,received:now),now:now);q.ingest([match(1,home:1)],now:now.addingTimeInterval(1));XCTAssertEqual(q.active?.kind,.correction) }
    func testFirstScoreNotFreshChange() { XCTAssertFalse(SBNotchEventLogic.isFreshChange(previous:match(status:"unknown"),seen:now,current:match(home:1),now:now)) }
    func testNoBaselineNoEvent() { XCTAssertFalse(SBNotchEventLogic.isFreshChange(previous:match(),seen:nil,current:match(home:1),now:now)) }
    func testReconnectNoEvent() { XCTAssertFalse(SBNotchEventLogic.isFreshChange(previous:match(),seen:now.addingTimeInterval(-181),current:match(home:1),now:now)) }
    func testUnchangedNoEvent() { XCTAssertFalse(SBNotchEventLogic.isFreshChange(previous:match(),seen:now,current:match(),now:now)) }
    func testScoreChangeEligible() { XCTAssertTrue(SBNotchEventLogic.isFreshChange(previous:match(),seen:now,current:match(home:1),now:now)) }
    func testEndChangeEligible() { XCTAssertTrue(SBNotchEventLogic.isFreshChange(previous:match(home:1),seen:now,current:match(home:1,status:"final"),now:now)) }
    func testCorrectionEligible() { XCTAssertTrue(SBNotchEventLogic.isFreshChange(previous:match(home:1),seen:now,current:match(),now:now)) }
    func testStaleNotPresentable() { XCTAssertFalse(SBNotchEventLogic.presentable(match(stale:true),now:now)) }
    func testPlannedKickoffNotEvent() { XCTAssertFalse(SBNotchEventLogic.presentable(match(status:"pre",offset:0),now:now)) }
    func testFutureScoreNotPresentable() { XCTAssertFalse(SBNotchEventLogic.presentable(match(home:1,offset:60),now:now)) }
    func testMissingKickoffNotPresentable() { XCTAssertFalse(SBNotchEventLogic.presentable(match(offset:nil),now:now)) }
    func testOldArchiveNotPresentable() { XCTAssertFalse(SBNotchEventLogic.presentable(match(home:1,status:"final",offset:-7*3600),now:now)) }
    func testWrongMatchNotChange() { XCTAssertFalse(SBNotchEventLogic.isFreshChange(previous:match(1),seen:now,current:match(2,home:1),now:now)) }
    func testKindsAreSpecific() { XCTAssertEqual(SBNotchEventLogic.kind(previous:match(),current:match(home:1)),.score);XCTAssertEqual(SBNotchEventLogic.kind(previous:match(home:1),current:match()),.correction);XCTAssertEqual(SBNotchEventLogic.kind(previous:match(home:1),current:match(home:1,status:"final")),.ended) }
    func testDeduplicateSameEvent() { var seen=SBNotchEventLedger();XCTAssertTrue(seen.accept("one",now:now));XCTAssertFalse(seen.accept("one",now:now.addingTimeInterval(60))) }
    func testAllowDistinctEvents() { var seen=SBNotchEventLedger();XCTAssertTrue(seen.accept("one",now:now));XCTAssertTrue(seen.accept("two",now:now)) }
    func testDedupExpires() { var seen=SBNotchEventLedger();XCTAssertTrue(seen.accept("one",now:now));XCTAssertTrue(seen.accept("one",now:now.addingTimeInterval(3600))) }
    func testVerifiedGoalRefinesWithoutRestart() { var q=SBNotchEventQueue();let event=item(1);q.enqueue(event,now:now);XCTAssertTrue(q.refineGoal(id:event.id,match:match(1,home:1)));XCTAssertEqual(q.active?.kind,.goal);XCTAssertEqual(q.until,now.addingTimeInterval(30)) }
    func testLateGoalDoesNotReplayClearedEvent() { var q=SBNotchEventQueue();let event=item(1);q.enqueue(event,now:now);q.clear();XCTAssertFalse(q.refineGoal(id:event.id,match:match(1,home:1)));XCTAssertNil(q.active) }
    func testOldGoalCannotOverwriteNewScore() { var q=SBNotchEventQueue();let event=item(1);q.enqueue(event,now:now);q.ingest([match(1,home:2)],now:now.addingTimeInterval(1));XCTAssertFalse(q.refineGoal(id:event.id,match:match(1,home:1)));XCTAssertEqual(q.active?.match.homeScore,2) }
}
