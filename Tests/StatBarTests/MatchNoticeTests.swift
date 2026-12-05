import XCTest
@testable import StatBar

final class MatchNoticeTests: XCTestCase {
    private var now: Date { Date(timeIntervalSince1970: 1_796_000_000) }
    private func match(_ status: String = "reported", h: Int = 1, a: Int = 0, kickoff: Date? = nil, detail: String = "") -> Match {
        Match(sport: .soccer, league: "ger.1", homeTeam: "Hamburger SV", awayTeam: "FC Bayern München",
            homeScore: h, awayScore: a, status: status, gameClock: "", detail: detail,
            homeLogo: nil, awayLogo: nil, kickoff: kickoff ?? now.addingTimeInterval(-3600), gameURL: nil,
            homeColor: nil, awayColor: nil, espnEventID: "oldb:notice-test", homeTeamID: nil, awayTeamID: nil, stage: nil)
    }
    private func before(h: Int = 0, a: Int = 0, known: Bool = true, final: Bool = false, age: Double = 60) -> MatchNoticeSnapshot {
        MatchNoticeSnapshot(home: h, away: a, hasScore: known, final: final, seen: now.addingTimeInterval(-age), revision: 1)
    }
    func testFirstSnapshotIsSilent() { XCTAssertEqual(MatchNoticeLogic.classify(old: nil, current: match(), now: now), .none) }
    func testFirstZeroReportIsNotGoal() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(known: false), current: match(h: 0), now: now), .none) }
    func testScoreChangeIsDetected() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(), current: match(), now: now), .score) }
    func testUnknownHasNoInventedScoreEvent() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(), current: match("unknown"), now: now), .none) }
    func testDecreaseIsCorrectionNotGoal() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(h: 1), current: match(h: 0), now: now), .correction) }
    func testFinishHasOwnEvent() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(), current: match("final"), now: now), .final) }
    func testChangedFinalIsCorrectionEvenIfScoreIncreases() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(h: 1, final: true), current: match("final", h: 2), now: now), .correction) }
    func testLongGapIsOneResumeSummary() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(age: 600), current: match(), now: now), .resumed) }
    func testFutureBaselineIsSilent() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(age: -60), current: match(), now: now), .none) }
    func testOldResultIsNotReplayed() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(), current: match("final", kickoff: now.addingTimeInterval(-7 * 3600)), now: now), .none) }
    func testStaleDataDoesNotTrigger() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(), current: match(detail: "Abruf fehlgeschlagen, gespeicherte Daten"), now: now), .none) }
    func testUnchangedStateIsSilent() { XCTAssertEqual(MatchNoticeLogic.classify(old: before(h: 1), current: match(), now: now), .none) }
    func testHomeGoalCandidate() { XCTAssertEqual(MatchNoticeLogic.singleGoal(old: before(), current: match()), "Hamburger SV") }
    func testAwayGoalCandidate() { XCTAssertEqual(MatchNoticeLogic.singleGoal(old: before(), current: match(h: 0, a: 1)), "FC Bayern München") }
    func testMultiGoalJumpIsNotSingleGoal() { XCTAssertNil(MatchNoticeLogic.singleGoal(old: before(), current: match(h: 2))) }
    func testFinalIsNotGoalCandidate() { XCTAssertNil(MatchNoticeLogic.singleGoal(old: before(), current: match("final"))) }
    func testReminderFifteenMinutesBefore() throws {
        let kickoff = now.addingTimeInterval(3600)
        let plans = MatchNoticeLogic.reminders(for: match("pre", kickoff: kickoff), options: .init(), now: now)
        XCTAssertEqual(plans.count, 1); XCTAssertEqual(try XCTUnwrap(plans.first).fireAt, kickoff.addingTimeInterval(-900))
    }
    func testExtraFiveProducesTwoDistinctPlans() {
        var options = MatchNoticeOptions(); options.extraFive = true
        let plans = MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(3600)), options: options, now: now)
        XCTAssertEqual(plans.count, 2); XCTAssertEqual(Set(plans.map(\.id)).count, 2)
    }
    func testFiveMinuteChoiceIsNotDuplicated() {
        var options = MatchNoticeOptions(); options.leadMinutes = 5; options.extraFive = true
        XCTAssertEqual(MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(3600)), options: options, now: now).count, 1)
    }
    func testPastReminderIsNotImmediatelyCaughtUp() {
        XCTAssertTrue(MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(600)), options: .init(), now: now).isEmpty)
    }
    func testDisabledReminderDoesNothing() {
        var options = MatchNoticeOptions(); options.reminder = false
        XCTAssertTrue(MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(3600)), options: options, now: now).isEmpty)
    }
    func testPlannedStartCanBeEnabledSeparately() {
        var options = MatchNoticeOptions(); options.reminder = false; options.plannedStart = true
        let plans = MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(3600)), options: options, now: now)
        XCTAssertEqual(plans.first?.title, "Geplanter Spielbeginn")
    }
    func testBeyondSevenDaysNotScheduled() {
        XCTAssertTrue(MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(8 * 86400)), options: .init(), now: now).isEmpty)
    }
    func testStaleScheduleNotRecreated() {
        XCTAssertTrue(MatchNoticeLogic.reminders(for: match("pre", kickoff: now.addingTimeInterval(3600), detail: "Abruf fehlgeschlagen"), options: .init(), now: now).isEmpty)
    }
    func testPollingDoesNotNeedLiveFlag() {
        XCTAssertEqual(MatchNoticeLogic.pollInterval(matches: [match()], idle: 600, active: 60, enabled: true, now: now), 60)
    }
    func testPollingNeverFasterThanMinute() {
        XCTAssertEqual(MatchNoticeLogic.pollInterval(matches: [match()], idle: 600, active: 5, enabled: true, now: now), 60)
    }
    func testPollingApproachesWindowInTime() {
        XCTAssertEqual(MatchNoticeLogic.pollInterval(matches: [match("pre", kickoff: now.addingTimeInterval(1200))], idle: 1800, active: 60, enabled: true, now: now), 300)
    }
    func testFinishedMatchesReturnToIdle() {
        XCTAssertEqual(MatchNoticeLogic.pollInterval(matches: [match("final")], idle: 600, active: 60, enabled: true, now: now), 600)
    }
    func testPollingWindowHasUpperBound() {
        XCTAssertEqual(MatchNoticeLogic.pollInterval(matches: [match(kickoff: now.addingTimeInterval(-4 * 3600))], idle: 600, active: 60, enabled: true, now: now), 600)
    }
    func testExistingDisabledPreferenceIsRespected() throws {
        let name = "StatBar.NoticeTests.\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { d.removePersistentDomain(forName: name) }
        d.set(false, forKey: "StatBarNotifyGoals")
        XCTAssertFalse(MatchNoticeOptions.load(d).scores)
        XCTAssertEqual(MatchNoticeOptions.load(d).leadMinutes, 15)
    }
}
