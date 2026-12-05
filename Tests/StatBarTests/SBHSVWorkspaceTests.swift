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
