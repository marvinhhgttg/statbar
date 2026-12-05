import Foundation
import XCTest
@testable import StatBar

final class SBHSVWorkspaceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func data(_ league: HSVSimLeague = .men, open: Set<Int> = [1,2], live: Bool = false) -> HSVFanData {
        let names = (0..<league.teamCount).map { $0 == 0 ? league.hsvName : "Team \($0 + 1)" }
        let table = names.enumerated().map { index, name in
            HSVTableTeam(name:name,points:24-index+(live && index == 0 ? 3 : 0),played:12,goalDifference:index-7,rank:index+1)
        }
        let fixtures = (0..<league.gamesPerRound).map { index in
            HSVFixture(id:index+1,home:names[2*index],away:names[2*index+1],
                kickoff:now.addingTimeInterval(open.contains(index+1) ? 3600 : -3600),finished:!open.contains(index+1),
                homeScore:!open.contains(index+1) || live ? 1 : nil,awayScore:!open.contains(index+1) || live ? 0 : nil,round:12,sourceUpdate:nil)
        }
        return HSVFanData(HSVSimSnapshot(season:2026,table:table,fixtures:fixtures,assembledAt:now,tableNetwork:now,gamesNetwork:now,
            liveBasis:live,liveDefaults:live ? [1:.home] : [:],league:league))
    }
    private func result(_ data: HSVFanData, goal: HSVFanGoal = .safety) throws -> HSVFanJoint {
        try HSVFanMath.joint(data,round:12,boundary:data.league.boundary,goal:goal,now:now)
    }
    private func rows(_ data: HSVFanData, goal: HSVFanGoal = .safety) throws -> [SBHSVProjectedRow] {
        try SBHSVWorkspaceLogic.rows(data,result:result(data,goal:goal),boundary:data.league.boundary,goal:goal)
    }
    private let best = HSVFanMetric(points:16,best:7,worst:9,gap:9)
    func testTieIsRange() throws { XCTAssertEqual(SBHSVWorkspaceLogic.rankRange([10,8,8,4],at:1),2...3) }
    func testAllTied() throws { XCTAssertEqual(SBHSVWorkspaceLogic.rankRange([7,7,7],at:1),1...3) }
    func testUniqueRank() throws { XCTAssertEqual(SBHSVWorkspaceLogic.rankRange([10,8,4],at:1),2...2) }
    func testInvalidIndex() throws { XCTAssertNil(SBHSVWorkspaceLogic.rankRange([10],at:1));XCTAssertNil(SBHSVWorkspaceLogic.rankRange([10],at:-1)) }
    func testEmptyRanks() throws { XCTAssertNil(SBHSVWorkspaceLogic.rankRange([],at:0)) }
    func testZeroPointTie() throws { XCTAssertEqual(SBHSVWorkspaceLogic.rankRange([5,0,0],at:2),2...3) }
    func testEquivalentTone() throws { XCTAssertEqual(SBHSVWorkspaceLogic.tone(best,best:best,goal:.safety,neutral:true),.equivalent) }
    func testChosenOptimumGreen() throws { XCTAssertEqual(SBHSVWorkspaceLogic.tone(best,best:best,goal:.safety,neutral:false),.favorable) }
    func testSafetyGapLossRed() throws { let x=HSVFanMetric(points:14,best:8,worst:10,gap:6);XCTAssertEqual(SBHSVWorkspaceLogic.tone(x,best:best,goal:.safety,neutral:false),.primaryLoss) }
    func testSafetyRankOnlyLossOrange() throws { let x=HSVFanMetric(points:16,best:7,worst:10,gap:9);XCTAssertEqual(SBHSVWorkspaceLogic.tone(x,best:best,goal:.safety,neutral:false),.secondaryLoss) }
    func testClimbWorstRankLossRed() throws { let x=HSVFanMetric(points:16,best:7,worst:10,gap:9);XCTAssertEqual(SBHSVWorkspaceLogic.tone(x,best:best,goal:.climb,neutral:false),.primaryLoss) }
    func testClimbBestRankLossRed() throws { let x=HSVFanMetric(points:16,best:8,worst:9,gap:9);XCTAssertEqual(SBHSVWorkspaceLogic.tone(x,best:best,goal:.climb,neutral:false),.primaryLoss) }
    func testClimbGapOnlyLossOrange() throws { let x=HSVFanMetric(points:16,best:7,worst:9,gap:6);XCTAssertEqual(SBHSVWorkspaceLogic.tone(x,best:best,goal:.climb,neutral:false),.secondaryLoss) }
    func testPointsOnlyLossOrange() throws { let x=HSVFanMetric(points:15,best:7,worst:9,gap:9);XCTAssertEqual(SBHSVWorkspaceLogic.tone(x,best:best,goal:.safety,neutral:false),.secondaryLoss) }
    func testEveryMensGameOnce() throws { let d=data();let g=SBHSVWorkspaceLogic.games(d,round:12);XCTAssertEqual(g.count,9);XCTAssertEqual(Set(g.map(\.id)).count,9) }
    func testEveryWomensGameOnce() throws { let d=data(.women);XCTAssertEqual(SBHSVWorkspaceLogic.games(d,round:12).count,7) }
    func testOwnGameFirst() throws { let d=data();XCTAssertTrue(d.involves(try XCTUnwrap(SBHSVWorkspaceLogic.games(d,round:12).first))) }
    func testWrongRoundNotSubstituted() throws { XCTAssertTrue(SBHSVWorkspaceLogic.games(data(),round:99).isEmpty) }
    func testFinishedGamesRemainVisible() throws { let d=data(open:[]);XCTAssertEqual(SBHSVWorkspaceLogic.games(d,round:12).count,9) }
    func testMensTableAllTeams() throws { XCTAssertEqual(try rows(data()).count,18) }
    func testWomensTableAllTeams() throws { XCTAssertEqual(try rows(data(.women)).count,14) }
    func testUniqueTeamRows() throws { let r=try rows(data());XCTAssertEqual(Set(r.map(\.id)).count,r.count) }
    func testHsvProjectionMatchesJointMetric() throws { let d=data();let r=try result(d);let t=try SBHSVWorkspaceLogic.rows(d,result:r,boundary:16,goal:.safety);let h=try XCTUnwrap(t.first{OpenLigaIdentity.same($0.name,d.league.hsvName)});XCTAssertEqual(h.points,r.best.points);XCTAssertEqual(h.bestRank,r.best.best);XCTAssertEqual(h.worstRank,r.best.worst) }
    func testLivePointsReplacedNotAddedTwice() throws { let d=data(live:true);let h=try XCTUnwrap(try rows(d).first{OpenLigaIdentity.same($0.name,d.league.hsvName)});XCTAssertEqual(h.points,27);XCTAssertEqual(h.delta,0) }
    func testFutureHsvWinAddsThree() throws { let d=data();let h=try XCTUnwrap(try rows(d).first{OpenLigaIdentity.same($0.name,d.league.hsvName)});XCTAssertEqual(h.points,27);XCTAssertEqual(h.delta,3) }
    func testBasisValuesRetained() throws { let d=data();for row in try rows(d){let old=try XCTUnwrap(d.table.first{$0.name==row.name});XCTAssertEqual(row.sourcePoints,old.points);XCTAssertEqual(row.sourcePlayed,old.played);XCTAssertEqual(row.sourceGoalDifference,old.goalDifference);XCTAssertEqual(row.sourceRank,old.rank)} }
    func testNoGoalDifferencePrediction() throws { let d=data();for row in try rows(d){XCTAssertEqual(row.sourceGoalDifference,d.table.first{$0.name==row.name}?.goalDifference)} }
    func testFinishedRoundNoExtraPoints() throws { let d=data(open:[]);for row in try rows(d){XCTAssertEqual(row.delta,0)} }
    func testProjectionDescendingPoints() throws { let t=try rows(data());XCTAssertEqual(t.map(\.points),t.map(\.points).sorted(by:>)) }
    func testEachRangeMatchesPoints() throws { let t=try rows(data());for (index,row) in t.enumerated(){XCTAssertEqual(SBHSVWorkspaceLogic.rankRange(t.map(\.points),at:index),row.bestRank...row.worstRank)} }
    func testDeltaAgainstDisplayedBasis() throws { for row in try rows(data()){XCTAssertEqual(row.delta,row.points-row.sourcePoints)} }
    func testClimbUsesSameValidatedPackage() throws { let d=data();let r=try result(d,goal:.climb);XCTAssertEqual(try SBHSVWorkspaceLogic.rows(d,result:r,boundary:16,goal:.climb).count,18) }
    func testMissingChoicesRejected() throws { let d=data();let r=try result(d);let bad=HSVFanJoint(round:r.round,count:r.count,equivalents:r.equivalents,best:r.best,lowGap:r.lowGap,highGap:r.highGap,choices:[:]);XCTAssertThrowsError(try SBHSVWorkspaceLogic.rows(d,result:bad,boundary:16,goal:.safety)) }
    func testWrongMetricRejected() throws { let d=data();let r=try result(d);let bad=HSVFanJoint(round:r.round,count:r.count,equivalents:r.equivalents,best:best,lowGap:r.lowGap,highGap:r.highGap,choices:r.choices);XCTAssertThrowsError(try SBHSVWorkspaceLogic.rows(d,result:bad,boundary:16,goal:.safety)) }
    func testWideLayoutHasRoomForBothPanes() throws { XCTAssertGreaterThanOrEqual(SBHSVWorkspaceLogic.wideMinimumWidth,SBHSVWorkspaceLogic.gameMinimumWidth + SBHSVWorkspaceLogic.tableWidth + SBHSVWorkspaceLogic.paneSpacing) }
    func testFullMensRoundStillValidates() throws { let d=data(open:Set(1...9));let r=try result(d);XCTAssertEqual(r.count,19683);XCTAssertEqual(try SBHSVWorkspaceLogic.rows(d,result:r,boundary:16,goal:.safety).count,18) }
}


final class SBHSVCompactLayout17Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func game(home: Int? = nil, away: Int? = nil, finished: Bool = false,
                      kickoff: Date? = nil) -> HSVFixture {
        HSVFixture(id: 1, home: "Hamburger SV", away: "Testverein", kickoff: kickoff,
                   finished: finished, homeScore: home, awayScore: away, round: 12, sourceUpdate: nil)
    }
    func testMissingScoreIsNotInventedAsZeroZero() {
        XCTAssertEqual(SBHSVCompactPresentation.score(game()), "–:–")
    }
    func testReportedZeroZeroIsVisible() {
        XCTAssertEqual(SBHSVCompactPresentation.score(game(home: 0, away: 0)), "0:0")
        XCTAssertEqual(SBHSVCompactPresentation.status(game(home: 0, away: 0), now: now), "Gemeldet*")
    }
    func testActualFinalScoreDoesNotUseAnOptimizedOutcome() {
        let value = game(home: 0, away: 2, finished: true)
        XCTAssertEqual(SBHSVCompactPresentation.score(value), "0:2")
        XCTAssertEqual(SBHSVCompactPresentation.status(value, now: now), "Endstand")
    }
    func testNegativeReportedGoalsAreNotDisplayedAsValidScore() {
        XCTAssertEqual(SBHSVCompactPresentation.score(game(home: -1, away: 0)), "–:–")
    }
    func testPartialScoreDoesNotInventMissingSide() {
        XCTAssertEqual(SBHSVCompactPresentation.score(game(home: 1)), "–:–")
        XCTAssertEqual(SBHSVCompactPresentation.score(game(away: 0)), "–:–")
    }
    func testFinalWithNoScoreIsExplicitlyIncomplete() {
        XCTAssertEqual(SBHSVCompactPresentation.status(game(finished: true), now: now), "Ende · Stand fehlt")
    }
    func testScheduledGameIsNotLabeledLive() {
        let value = game(kickoff: now.addingTimeInterval(3600))
        XCTAssertTrue(SBHSVCompactPresentation.status(value, now: now).hasPrefix("Geplant "))
        XCTAssertEqual(SBHSVCompactPresentation.score(value), "–:–")
    }
    func testStartedOrUndatedGameWithNoScoreHasUnknownStatus() {
        XCTAssertEqual(SBHSVCompactPresentation.status(game(kickoff: now.addingTimeInterval(-3600)), now: now), "Status offen")
        XCTAssertEqual(SBHSVCompactPresentation.status(game(), now: now), "Status offen")
    }
    func testCompactOutcomeCodesRetainAllThreeOutcomes() {
        XCTAssertEqual(HSVSimOutcome.allCases.map { SBHSVCompactPresentation.code($0) }, ["1", "X", "2"])
    }
    func testCompactLayoutKeepsRoomForBothPanes() {
        XCTAssertGreaterThanOrEqual(SBHSVWorkspaceLogic.gameMinimumWidth, 440)
        XCTAssertGreaterThanOrEqual(SBHSVWorkspaceLogic.tableWidth, 300)
        XCTAssertGreaterThanOrEqual(SBHSVWorkspaceLogic.wideMinimumWidth,
            SBHSVWorkspaceLogic.gameMinimumWidth + SBHSVWorkspaceLogic.tableWidth + SBHSVWorkspaceLogic.paneSpacing)
        XCTAssertLessThan(SBHSVWorkspaceLogic.wideMinimumWidth, 980)
    }
}


final class SBHSVPaneHeight18Tests: XCTestCase {
    func testGameViewportShowsMoreRowsWithoutShrinkingContent() {
        XCTAssertEqual(SBHSVWorkspaceLogic.gameViewportHeight, 980)
        XCTAssertGreaterThan(SBHSVWorkspaceLogic.gameViewportHeight, 520)
    }
    func testTableViewportShowsMoreRowsWithReadableComparisonColumns() {
        XCTAssertEqual(SBHSVWorkspaceLogic.tableViewportHeight, 900)
        XCTAssertGreaterThan(SBHSVWorkspaceLogic.tableViewportHeight, 480)
        XCTAssertEqual(SBHSVWorkspaceLogic.wideMinimumWidth, 800)
        XCTAssertEqual(SBHSVWorkspaceLogic.tableWidth, 330)
    }
    func testBothScrollViewportsRemainFiniteAndBounded() {
        XCTAssertTrue(SBHSVWorkspaceLogic.gameViewportHeight.isFinite)
        XCTAssertTrue(SBHSVWorkspaceLogic.tableViewportHeight.isFinite)
        XCTAssertLessThanOrEqual(SBHSVWorkspaceLogic.gameViewportHeight, 1100)
        XCTAssertLessThanOrEqual(SBHSVWorkspaceLogic.tableViewportHeight, 1100)
    }
}


final class SBHSVLiveWish19Tests: XCTestCase {
    private let best = HSVFanMetric(points: 16, best: 7, worst: 9, gap: 9)
    private func reason(_ metric: HSVFanMetric? = nil, neutral: Bool = false,
                        empty: Bool = false, score: Bool = false) -> SBMatchdayReason {
        let game = HSVFixture(id: 1, home: "Hamburger SV", away: "Testverein", kickoff: nil,
            finished: false, homeScore: score ? 0 : nil, awayScore: score ? 0 : nil, round: 12, sourceUpdate: nil)
        return SBMatchdayReason(fixture: game, chosen: .away,
            alternatives: empty ? [] : [SBOutcomeComparison(outcome: .home, metric: metric ?? best),
                SBOutcomeComparison(outcome: .draw, metric: metric ?? best), SBOutcomeComparison(outcome: .away, metric: best)],
            equivalent: neutral ? HSVSimOutcome.allCases : [.away])
    }
    func testMissingMappedOutcomeIsPending() {
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(), reported: nil, best: best, goal: .safety), .pending)
    }
    func testExactWishOutcomeMatches() {
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(), reported: .away, best: best, goal: .safety), .matches)
    }
    func testDifferentButEqualOutcomeIsNotWrong() {
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(), reported: .draw, best: best, goal: .safety), .equivalent)
    }
    func testSafetyGapLossIsPrimary() {
        let worse = HSVFanMetric(points: 14, best: 8, worst: 11, gap: 6)
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(worse), reported: .draw, best: best, goal: .safety), .primaryLoss)
    }
    func testSafetyRankOnlyLossIsSecondary() {
        let worse = HSVFanMetric(points: 16, best: 8, worst: 10, gap: 9)
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(worse), reported: .home, best: best, goal: .safety), .secondaryLoss)
    }
    func testClimbRankLossIsPrimary() {
        let worse = HSVFanMetric(points: 16, best: 8, worst: 10, gap: 9)
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(worse), reported: .home, best: best, goal: .climb), .primaryLoss)
    }
    func testClimbGapOnlyLossIsSecondary() {
        let worse = HSVFanMetric(points: 16, best: 7, worst: 9, gap: 8)
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(worse), reported: .draw, best: best, goal: .climb), .secondaryLoss)
    }
    func testNeutralAlternativeRemainsEquivalent() {
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(neutral: true), reported: .home, best: best, goal: .safety), .equivalent)
    }
    func testMissingAlternativeDoesNotInventComparison() {
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(empty: true), reported: .draw, best: best, goal: .safety), .unavailable)
    }
    func testRawZeroZeroWithoutMappedSourceOutcomeStaysPending() {
        XCTAssertEqual(SBHSVLiveWishLogic.relation(reason(score: true), reported: nil, best: best, goal: .safety), .pending)
    }
    func testRankTransitionKeepsLiveRankAndWishRangeDistinct() {
        let row = SBHSVProjectedRow(name: "Hamburger SV", sourceRank: 14, sourcePoints: 14,
            sourcePlayed: 12, sourceGoalDifference: -1, points: 16, bestRank: 7, worstRank: 9)
        XCTAssertEqual(SBHSVLiveWishLogic.rankTransition(row), "14→7–9")
        XCTAssertEqual(row.delta, 2)
    }
    func testTallerComparisonLayoutKeepsEnoughWidthAndFiniteHeight() {
        XCTAssertEqual(SBHSVWorkspaceLogic.gameViewportHeight, 980)
        XCTAssertEqual(SBHSVWorkspaceLogic.tableViewportHeight, 900)
        XCTAssertGreaterThanOrEqual(SBHSVWorkspaceLogic.wideMinimumWidth,
            SBHSVWorkspaceLogic.gameMinimumWidth + SBHSVWorkspaceLogic.tableWidth + SBHSVWorkspaceLogic.paneSpacing)
        XCTAssertTrue(SBHSVWorkspaceLogic.gameViewportHeight.isFinite)
    }
}


final class SBHSVUnifiedLive20Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func fixture(_ home: Int = 3, _ away: Int = 10, finished: Bool = false,
                         future: Bool = false, score: Bool = true, zero: Bool = false) -> HSVFixture {
        func name(_ i: Int) -> String { i == 11 ? "Hamburger SV" : "Team \(i + 1)" }
        return HSVFixture(id: 1, home: name(home), away: name(away), kickoff: now.addingTimeInterval(future ? 3600 : -900),
            finished: finished, homeScore: score ? (zero ? 0 : 1) : nil, awayScore: score ? (zero ? 0 : 1) : nil,
            round: 12, sourceUpdate: nil)
    }
    private func data(_ game: HSVFixture, reported: Bool = true, duplicate: Bool = false) -> HSVFanData {
        let values = [26,24,24,23,22,19,16,16,14,14,14,14,13,13,13,8,8,7]
        let table = values.enumerated().map { index, points in
            HSVTableTeam(name: index == 11 ? "Hamburger SV" : "Team \(index + 1)", points: points,
                played: 12, goalDifference: 0, rank: index + 1)
        }
        let outcome: HSVSimOutcome = game.homeScore == game.awayScore ? .draw : .away
        var snapshot = HSVSimSnapshot(season: 2026, table: table, fixtures: duplicate ? [game,game] : [game],
            assembledAt: now, tableNetwork: now, gamesNetwork: now)
        snapshot.liveBasis = true
        snapshot.liveDefaults = reported && !game.finished ? [game.id: outcome] : [:]
        return HSVFanData(snapshot)
    }
    private func evaluate(_ game: HSVFixture, goal: HSVFanGoal = .safety, boundary: Int = 16,
                          reported: Bool = true, date: Date? = nil) throws -> SBHSVUnifiedLiveEvaluation {
        try SBHSVUnifiedLiveLogic.evaluate(data(game, reported: reported), game: game, now: date ?? now, boundary: boundary, goal: goal)
    }
    func testReportedCurrentMetricEqualsTheLiveBasis() throws {
        let game = fixture(); let value = try evaluate(game)
        XCTAssertEqual(value.current?.points, 14); XCTAssertEqual(value.current?.gap, 6)
        XCTAssertEqual(value.current?.rankText, "9–12")
    }
    func testLeipzigStyleDrawRankLossIsSecondaryForSafety() throws {
        let value = try evaluate(fixture())
        XCTAssertEqual(value.selectedTone, .warning); XCTAssertEqual(value.badge, "Nebenziel schlechter")
    }
    func testSameRankLossIsPrimaryForClimb() throws {
        XCTAssertEqual(try evaluate(fixture(), goal: .climb).selectedTone, .negative)
    }
    func testGap17BreaksAnOtherwiseEqualComparisonWithoutChangingThePrimaryGoal() throws {
        let game = HSVFixture(id: 1, home: "Team 5", away: "Team 16", kickoff: now.addingTimeInterval(-900),
            finished: false, homeScore: 0, awayScore: 1, round: 12, sourceUpdate: nil)
        let value = try evaluate(game)
        XCTAssertFalse(value.neutral); XCTAssertEqual(value.selectedTone, .warning)
        XCTAssertEqual(Set(value.metrics.map(\.gap)), Set([6]))
        XCTAssertTrue(value.reason(.away).contains("Platz 17")); XCTAssertTrue(value.reason(.away).contains("Platz 16 unverändert"))
    }
    func testExplicitGap17BoundaryChangesTheSameEvaluation() throws {
        let game = HSVFixture(id: 1, home: "Team 5", away: "Team 16", kickoff: now.addingTimeInterval(-900),
            finished: false, homeScore: 0, awayScore: 1, round: 12, sourceUpdate: nil)
        XCTAssertEqual(try evaluate(game, boundary: 17).selectedTone, .negative)
    }
    func testOwnReportedDrawIsReplacedNotAddedTwice() throws {
        let value = try evaluate(fixture(16,11))
        XCTAssertEqual(value.metric(.draw).points, 14)
        XCTAssertEqual(value.metric(.away).points, 16)
        XCTAssertEqual(value.metric(.home).points, 13)
    }
    func testOwnDrawIsWorseThanWinningOnLiveBasis() throws {
        XCTAssertEqual(try evaluate(fixture(16,11)).selectedTone, .negative)
    }
    func testFutureUnscoredFixtureIsNotAReportedDraw() throws {
        let value = try evaluate(fixture(future: true, score: false), reported: false)
        XCTAssertEqual(value.phase, .scheduled); XCTAssertNil(value.selected); XCTAssertNil(value.current)
    }
    func testFutureZeroZeroIsRejectedRatherThanRated() {
        XCTAssertThrowsError(try evaluate(fixture(future: true, zero: true), reported: false))
    }
    func testStaleSnapshotIsRejected() {
        XCTAssertThrowsError(try evaluate(fixture(), date: now.addingTimeInterval(181)))
    }
    func testDuplicateFixtureIsRejected() {
        let game = fixture()
        XCTAssertThrowsError(try SBHSVUnifiedLiveLogic.evaluate(data(game, duplicate: true), game: game, now: now, boundary: 16, goal: .safety))
    }
    func testInvalidBoundaryIsRejected() { XCTAssertThrowsError(try evaluate(fixture(), boundary: 0)) }
    func testFinishedSelectedMetricStillEqualsCurrentBasis() throws {
        let value = try evaluate(fixture(finished: true))
        XCTAssertEqual(value.phase, .finished); XCTAssertEqual(value.current?.points, 14); XCTAssertEqual(value.current?.gap, 6)
    }
    func testBothConsumersReceiveIdenticalMetricsAndCaptions() throws {
        let game = fixture(), snapshot = data(fixture())
        let left = try SBHSVUnifiedLiveLogic.evaluate(snapshot, game: game, now: now, boundary: 16, goal: .safety)
        let right = try SBHSVUnifiedLiveLogic.evaluate(snapshot, game: game, now: now, boundary: 16, goal: .safety)
        for outcome in HSVSimOutcome.allCases { XCTAssertEqual(left.metric(outcome), right.metric(outcome)); XCTAssertEqual(left.tone(outcome), right.tone(outcome)) }
        XCTAssertEqual(left.badge, right.badge)
    }
    func testEqualOutcomesAreAllPreferred() throws {
        let game = fixture(0,1)
        let value = try evaluate(game)
        XCTAssertTrue(value.neutral); XCTAssertEqual(value.preferred.count, 3)
    }
    func testPolicyExplicitlyNamesLowerRankTieBreaks() {
        XCTAssertEqual(SBHSVUnifiedLiveLogic.policy(goal: .safety, boundary: 16), "Abstand zu Platz 16 → Punkterang → HSV-Punkte → Abstand 17/18")
        XCTAssertEqual(SBHSVUnifiedLiveLogic.caption(.negative), "Hauptziel schlechter")
    }
}


final class SBHSVLowerGap21Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func sample(_ league: HSVSimLeague = .men) -> HSVFanData {
        let values = league == .men ? [26,24,24,23,22,19,16,16,14,14,14,14,13,13,13,8,8,7] : [26,24,24,23,22,19,16,16,14,14,14,14,8,7]
        let names = values.indices.map { $0 == 11 ? league.hsvName : "Team \($0 + 1)" }
        let table = values.enumerated().map { HSVTableTeam(name: names[$0.offset], points: $0.element, played: 12, goalDifference: 0, rank: $0.offset + 1) }
        let away = league == .men ? 15 : 13
        var games = [HSVFixture(id: 1, home: names[4], away: names[away], kickoff: now.addingTimeInterval(-900), finished: false,
            homeScore: 0, awayScore: 1, round: 12, sourceUpdate: nil)]
        let rest = names.indices.filter { $0 != 4 && $0 != away }
        for i in stride(from: 0, to: rest.count, by: 2) {
            games.append(HSVFixture(id: games.count + 1, home: names[rest[i]], away: names[rest[i+1]], kickoff: now.addingTimeInterval(-3600),
                finished: true, homeScore: 1, awayScore: 0, round: 12, sourceUpdate: nil))
        }
        return HSVFanData(HSVSimSnapshot(season: 2026, table: table, fixtures: games, assembledAt: now, tableNetwork: now,
            gamesNetwork: now, liveBasis: true, liveDefaults: [1:.away], league: league))
    }
    private func rating(_ data: HSVFanData, boundary: Int = 16, goal: HSVFanGoal = .safety) throws -> SBHSVUnifiedLiveEvaluation {
        try SBHSVUnifiedLiveLogic.evaluate(data, game: data.fixtures[0], now: now, boundary: boundary, goal: goal)
    }
    func testMenHaveExactlyTwoLowerGapsAtBoundary16() throws {
        XCTAssertEqual(try rating(sample()).current?.lowerGaps.count, 2)
    }
    func testGladbachAlternativesKeepThePrimaryGapAtSix() throws {
        XCTAssertEqual(try rating(sample()).metrics.map(\.gap), [6,6,6])
    }
    func testGladbachWinningIsASecondaryLossNotEqualOrPrimary() throws {
        XCTAssertEqual(try rating(sample()).selectedTone, .warning)
    }
    func testOnlyLeverkusenWinIsPreferred() throws {
        XCTAssertEqual(try rating(sample()).preferred, [.home])
    }
    func testDrawIsWorseOnlyAtPlace18() throws {
        let value = try rating(sample()); XCTAssertEqual(value.tone(.draw), .warning); XCTAssertTrue(value.reason(.draw).contains("Platz 18"))
    }
    func testExplanationNames17WithoutClaimingPrimaryGapChanged() throws {
        let text = try rating(sample()).reason(.away); XCTAssertTrue(text.contains("Platz 17")); XCTAssertTrue(text.contains("Platz 16 unverändert"))
    }
    func testPreferredExplanationAlsoNamesLowerCriterion() throws {
        let text = try rating(sample()).reason(.home); XCTAssertTrue(text.contains("Platz 17")); XCTAssertTrue(text.contains("Platz 16 unverändert"))
    }
    func testCompetitionWishesDoNotHideTheLowerGapOnlyGame() throws {
        let d = sample(); let wishes = try HSVFanMath.wishes(d, round: 12, boundary: 16, goal: .safety, now: now); let wish = try XCTUnwrap(wishes.first { $0.id == 1 }); XCTAssertGreaterThan(wish.influence, 0); XCTAssertEqual(wish.preferred, [.home]); XCTAssertTrue(wish.explanation.contains("Δ17")); XCTAssertTrue(wish.explanation.contains("Δ18"))
    }
    func testJointWishUsesTheSameTieBreak() throws {
        let d = sample(); let joint = try HSVFanMath.joint(d, round: 12, boundary: 16, goal: .safety, now: now); XCTAssertEqual(joint.choices[1], .home); XCTAssertEqual(joint.equivalents, 1)
    }
    func testJointProofRetainsAndChecksBothLowerGaps() throws {
        let d = sample(); let joint = try HSVFanMath.joint(d, round: 12, boundary: 16, goal: .safety, now: now); let proof = try SBMatchdayLogic.proof(d, result: joint, boundary: 16, goal: .safety); XCTAssertEqual(proof.best.lowerGaps, joint.best.lowerGaps); XCTAssertEqual(proof.reasons.first?.equivalent, [.home])
    }
    func testPrimaryGapStillOutranksHugeLowerAdvantages() throws {
        let a = HSVFanMetric(points: 14, best: 9, worst: 12, gap: 7, lowerGaps: [0,0]); let b = HSVFanMetric(points: 14, best: 9, worst: 12, gap: 6, lowerGaps: [100,100]); XCTAssertTrue(HSVAnalysisMath.better(HSVFanMath.priority(a, goal: .safety), than: HSVFanMath.priority(b, goal: .safety)))
    }
    func testRankStillOutranksLowerGapsWhenPrimaryEqual() throws {
        let a = HSVFanMetric(points: 14, best: 9, worst: 11, gap: 6, lowerGaps: [0,0]); let b = HSVFanMetric(points: 14, best: 9, worst: 12, gap: 6, lowerGaps: [100,100]); XCTAssertTrue(HSVAnalysisMath.better(HSVFanMath.priority(a, goal: .safety), than: HSVFanMath.priority(b, goal: .safety)))
    }
    func testOwnPointsStillOutrankLowerGaps() throws {
        let a = HSVFanMetric(points: 15, best: 9, worst: 12, gap: 6, lowerGaps: [0,0]); let b = HSVFanMetric(points: 14, best: 9, worst: 12, gap: 6, lowerGaps: [100,100]); XCTAssertTrue(HSVAnalysisMath.better(HSVFanMath.priority(a, goal: .safety), than: HSVFanMath.priority(b, goal: .safety)))
    }
    func testWomenOnlyUseRealLowerPlace14() throws {
        let value = try rating(sample(.women), boundary: 13); XCTAssertEqual(value.metrics.map(\.gap), [6,6,6]); XCTAssertEqual(value.current?.lowerGaps.count, 1); XCTAssertEqual(value.selectedTone, .warning); XCTAssertTrue(value.reason(.away).contains("Platz 14")); XCTAssertFalse(value.reason(.away).contains("Platz 16"))
    }
    func testLastPlaceHasNoInventedLowerPlaces() throws {
        XCTAssertTrue(try rating(sample(), boundary: 18).best.lowerGaps.isEmpty)
    }
    func testWomenPolicyCannotInventPlaces15To18() throws {
        XCTAssertEqual(HSVFanMath.policy(goal: .safety, boundary: 13, teamCount: 14), "Abstand zu Platz 13 → Punkterang → HSV-Punkte → Abstand 14")
    }
    func testClimbRetainsRankAsPrimary() throws {
        let value = try rating(sample(), goal: .climb); XCTAssertEqual(value.selectedTone, .warning); XCTAssertEqual(value.preferred, [.home])
    }
    func testExplicitPlace17StillMakesThatGapPrimary() throws {
        XCTAssertEqual(try rating(sample(), boundary: 17).selectedTone, .negative)
    }
    func testSimulatorAndFanMetricUseIdenticalSafetyPriority() throws {
        let d = sample(); let p = d.table.map(\.points); let fan = try HSVFanMath.metric(points: p, hsv: 11, boundary: 16); XCTAssertEqual(try HSVSimRules.projection(p, hsv: 11, label: "test", league: .men).priority, HSVFanMath.priority(fan, goal: .safety))
    }
    func testAll64CrossTargetRankingVectors() throws {
        struct Vector: Decodable { let points: [Int]; let hsv: Int; let boundary: Int; let climb: Bool; let expected: [Int] }
        let vectors = try JSONDecoder().decode([Vector].self, from: Data(#"[{"points":[0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2],"hsv":0,"boundary":1,"climb":false,"expected":[-36,-18,-18,0,-33,-32,-29,-28,-25,-22,-21,-18,-17,-14,-11,-10,-7,-6,-3,-2,0]},{"points":[7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9],"hsv":5,"boundary":2,"climb":true,"expected":[-6,-6,-10,25,-7,-4,-3,0,1,4,7,8,11,12,15,16,18,19,22,23]},{"points":[14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16],"hsv":10,"boundary":3,"climb":false,"expected":[-19,-13,-13,13,-18,-15,-12,-11,-8,-7,-4,-3,-1,0,3,4,7,8,11]},{"points":[21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23],"hsv":15,"boundary":4,"climb":true,"expected":[-18,-18,-27,1,-26,-23,-22,-20,-19,-16,-15,-12,-11,-8,-5,-4,-1,0]},{"points":[28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30],"hsv":2,"boundary":5,"climb":false,"expected":[-15,-12,-12,13,-14,-11,-10,-7,-6,-3,0,1,4,5,8,11,12]},{"points":[35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0],"hsv":7,"boundary":6,"climb":true,"expected":[-17,-17,-25,1,-22,-19,-18,-15,-14,-11,-8,-7,-4,-3,0,1]},{"points":[5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7],"hsv":12,"boundary":7,"climb":false,"expected":[4,-5,-5,26,7,10,11,14,15,18,19,21,22,25,26]},{"points":[12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14],"hsv":17,"boundary":8,"climb":true,"expected":[-11,-11,-5,14,-4,-1,0,2,3,6,7,10,11,14]},{"points":[19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21],"hsv":4,"boundary":9,"climb":false,"expected":[7,-5,-5,26,8,11,12,15,16,19,22,23,26]},{"points":[26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28],"hsv":9,"boundary":10,"climb":true,"expected":[-12,-12,-4,14,-3,0,3,4,7,8,11,14]},{"points":[33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35],"hsv":14,"boundary":11,"climb":false,"expected":[-15,-18,-18,2,-12,-11,-8,-5,-4,-1,0]},{"points":[3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5],"hsv":1,"boundary":12,"climb":true,"expected":[-11,-11,1,14,4,5,8,9,11,12]},{"points":[10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12],"hsv":6,"boundary":13,"climb":false,"expected":[-8,-17,-17,2,-7,-4,-3,0,1]},{"points":[17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19],"hsv":11,"boundary":14,"climb":true,"expected":[-5,-5,18,27,19,22,25,26]},{"points":[24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26],"hsv":16,"boundary":15,"climb":false,"expected":[7,-12,-12,15,10,11,14]},{"points":[31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33],"hsv":3,"boundary":16,"climb":true,"expected":[-5,-5,23,27,26,27]},{"points":[1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3],"hsv":8,"boundary":17,"climb":false,"expected":[14,-10,-10,15,15]},{"points":[8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10],"hsv":13,"boundary":18,"climb":true,"expected":[-17,-17,3,3]},{"points":[15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17],"hsv":0,"boundary":1,"climb":false,"expected":[-21,-11,-11,15,-18,-17,-14,-11,-10,-7,-6,-3,-2,0,1,4,5,8,9,12,15]},{"points":[22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24],"hsv":5,"boundary":2,"climb":true,"expected":[-17,-17,-30,3,-29,-26,-25,-22,-21,-19,-18,-15,-14,-11,-10,-7,-4,-3,0,1]},{"points":[29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31],"hsv":10,"boundary":3,"climb":false,"expected":[-4,-6,-6,28,-3,-1,0,3,4,7,8,11,14,15,18,19,22,25,26]},{"points":[36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1],"hsv":15,"boundary":4,"climb":true,"expected":[-11,-11,-15,16,-12,-11,-8,-5,-4,-1,0,3,6,7,10,11,14,15]},{"points":[6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8],"hsv":2,"boundary":5,"climb":false,"expected":[1,-4,-4,28,4,5,8,11,12,15,16,19,20,22,23,26,27]},{"points":[13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15],"hsv":7,"boundary":6,"climb":true,"expected":[-10,-10,-8,16,-7,-4,-3,0,1,3,4,7,8,11,12,15]},{"points":[20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22],"hsv":12,"boundary":7,"climb":false,"expected":[-18,-16,-16,4,-16,-15,-12,-11,-8,-7,-4,-1,0,3,4]},{"points":[27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29],"hsv":17,"boundary":8,"climb":true,"expected":[-4,-4,7,29,10,11,14,17,18,21,22,25,28,29]},{"points":[34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36],"hsv":4,"boundary":9,"climb":false,"expected":[-15,-16,-16,4,-14,-11,-10,-7,-4,-3,0,1,4]},{"points":[4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6],"hsv":9,"boundary":10,"climb":true,"expected":[-4,-4,14,29,15,18,19,22,23,25,26,29]},{"points":[11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13],"hsv":14,"boundary":11,"climb":false,"expected":[3,-10,-10,17,4,6,7,10,11,14,15]},{"points":[18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20],"hsv":1,"boundary":12,"climb":true,"expected":[-4,-4,15,29,16,19,20,23,26,27]},{"points":[25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27],"hsv":6,"boundary":13,"climb":false,"expected":[4,-11,-11,17,7,8,11,12,15]},{"points":[32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34],"hsv":11,"boundary":14,"climb":true,"expected":[-16,-16,-4,5,-1,0,3,4]},{"points":[2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4],"hsv":16,"boundary":15,"climb":false,"expected":[25,-4,-4,30,26,28,29]},{"points":[9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11],"hsv":3,"boundary":16,"climb":true,"expected":[-15,-15,1,5,4,5]},{"points":[16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18],"hsv":8,"boundary":17,"climb":false,"expected":[29,-3,-3,30,30]},{"points":[23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25],"hsv":13,"boundary":18,"climb":true,"expected":[-10,-10,18,18]},{"points":[30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32],"hsv":0,"boundary":1,"climb":false,"expected":[-6,-4,-4,30,-3,-2,0,1,4,5,8,9,12,15,16,19,20,23,26,27,30]},{"points":[0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2],"hsv":5,"boundary":2,"climb":true,"expected":[-9,-9,-15,18,-14,-11,-10,-7,-4,-3,0,1,4,7,8,11,12,15,16,18]},{"points":[7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9],"hsv":10,"boundary":3,"climb":false,"expected":[-26,-16,-16,6,-23,-22,-19,-18,-15,-12,-11,-8,-7,-4,-3,-1,0,3,4]},{"points":[14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16],"hsv":15,"boundary":4,"climb":true,"expected":[-4,-4,0,31,3,6,7,10,11,14,15,17,18,21,22,25,26,29]},{"points":[21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23],"hsv":2,"boundary":5,"climb":false,"expected":[-21,-15,-15,6,-18,-17,-15,-14,-11,-10,-7,-6,-3,0,1,4,5]},{"points":[28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30],"hsv":7,"boundary":6,"climb":true,"expected":[-3,-3,4,31,7,8,11,12,15,18,19,22,23,26,29,30]},{"points":[35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0],"hsv":12,"boundary":7,"climb":false,"expected":[-4,-9,-9,19,-1,0,3,4,7,10,11,14,15,18,19]},{"points":[5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7],"hsv":17,"boundary":8,"climb":true,"expected":[-14,-14,-12,7,-9,-8,-5,-4,-1,0,2,3,6,7]},{"points":[12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14],"hsv":4,"boundary":9,"climb":false,"expected":[1,-8,-8,19,4,5,7,8,11,12,15,16,19]},{"points":[19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21],"hsv":9,"boundary":10,"climb":true,"expected":[-15,-15,-11,7,-8,-7,-4,-3,0,3,4,7]},{"points":[26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28],"hsv":14,"boundary":11,"climb":false,"expected":[15,-3,-3,32,18,21,22,25,26,29,32]},{"points":[33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35],"hsv":1,"boundary":12,"climb":true,"expected":[-15,-15,-7,7,-6,-3,0,1,4,5]},{"points":[3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5],"hsv":6,"boundary":13,"climb":false,"expected":[22,-3,-3,32,23,26,27,29,30]},{"points":[10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12],"hsv":11,"boundary":14,"climb":true,"expected":[-8,-8,11,20,14,15,18,19]},{"points":[17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19],"hsv":16,"boundary":15,"climb":false,"expected":[0,-15,-15,8,3,6,7]},{"points":[24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26],"hsv":3,"boundary":16,"climb":true,"expected":[-9,-9,15,20,16,19]},{"points":[31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33],"hsv":8,"boundary":17,"climb":false,"expected":[7,-14,-14,8,8]},{"points":[1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3],"hsv":13,"boundary":18,"climb":true,"expected":[-2,-2,33,33]},{"points":[8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10],"hsv":0,"boundary":1,"climb":false,"expected":[-28,-14,-14,8,-25,-22,-21,-18,-17,-14,-11,-10,-7,-6,-3,-2,0,1,4,5,8]},{"points":[15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17],"hsv":5,"boundary":2,"climb":true,"expected":[-2,-2,0,33,1,4,7,8,11,12,15,16,18,19,22,23,26,27,30,33]},{"points":[22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24],"hsv":10,"boundary":3,"climb":false,"expected":[-11,-9,-9,21,-8,-7,-4,-3,-1,0,3,4,7,8,11,14,15,18,19]},{"points":[29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31],"hsv":15,"boundary":4,"climb":true,"expected":[-15,-15,-22,9,-20,-19,-16,-15,-12,-11,-8,-5,-4,-1,0,3,6,7]},{"points":[36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1],"hsv":2,"boundary":5,"climb":false,"expected":[-7,-8,-8,21,-6,-3,0,1,4,5,8,11,12,15,16,19,20]},{"points":[6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8],"hsv":7,"boundary":6,"climb":true,"expected":[-13,-13,-15,9,-14,-11,-8,-7,-4,-3,0,1,3,4,7,8]},{"points":[13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15],"hsv":12,"boundary":7,"climb":false,"expected":[11,-2,-2,34,14,15,18,19,21,22,25,26,29,30,33]},{"points":[20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22],"hsv":17,"boundary":8,"climb":true,"expected":[-7,-7,2,22,3,6,7,10,11,14,17,18,21,22]},{"points":[27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29],"hsv":4,"boundary":9,"climb":false,"expected":[15,-1,-1,34,16,19,22,23,26,27,30,33,34]},{"points":[34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36],"hsv":9,"boundary":10,"climb":true,"expected":[-8,-8,4,22,7,8,11,14,15,18,19,22]}]"#.utf8))
        XCTAssertEqual(vectors.count, 64)
        for v in vectors { let metric = try HSVFanMath.metric(points: v.points, hsv: v.hsv, boundary: v.boundary); XCTAssertEqual(HSVFanMath.priority(metric, goal: v.climb ? .climb : .safety), v.expected) }
    }
}
