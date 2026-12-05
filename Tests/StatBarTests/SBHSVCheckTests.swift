import Foundation
import XCTest
@testable import StatBar

final class SBHSVCheckTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func input(own: Bool = true, fixtures custom: [HSVFixture]? = nil) -> HSVAnalysisInput {
        let table = (0..<18).map { HSVTableTeam(name:$0 == 0 ? "Hamburger SV" : "Verein \($0)",points:24-$0,played:12,goalDifference:0,rank:$0+1) }
        let games = custom ?? (0..<9).map { HSVFixture(id:$0+1,home:table[2*$0].name,away:table[2*$0+1].name,kickoff:now.addingTimeInterval(3600),finished:false,homeScore:nil,awayScore:nil,round:12,sourceUpdate:nil) }
        return HSVAnalysisInput(assembledAt:now,season:2026,table:table,round:12,fixtures:games,ownGame:own ? games.first(where: \.involvesHSV) : nil,nextGame:games.first,hsvForm:[],opponentForm:[],hasWeekendGames:true,stale:false,lastScoreNetwork:now,lastTableNetwork:now)
    }
    private func projection(_ label: String = "Test", gap: Int = 6, g17: Int = 8, g18: Int = 9, best: Int = 10, worst: Int = 12, points: Int = 16) -> HSVProjection {
        HSVProjection(label:label,hsvPoints:points,gap16:gap,gap17:g17,gap18:g18,bestRank:best,worstRank:worst)
    }
    private func report(_ value: HSVAnalysisInput, baseline: HSVProjection? = nil) throws -> HSVAnalysisReport {
        let resolved: HSVProjection
        if let baseline { resolved = baseline }
        else { resolved = try HSVAnalysisMath.projection(table:value.table,label:"Basis") }
        return HSVAnalysisReport(id:UUID().uuidString,createdAt:now,phase:"Test",input:value,baseline:resolved,
            scenarios:try HSVAnalysisMath.scenarios(value),wishes:try HSVAnalysisMath.wishes(value),narrative:"Gespeicherter Testtext",engine:"Regelbasiert",note:nil)
    }
    func testSignedPositive() throws { XCTAssertEqual(SBHSVCheckLogic.signed(6),"+6") }
    func testSignedZero() throws { XCTAssertEqual(SBHSVCheckLogic.signed(0),"0") }
    func testSignedNegative() throws { XCTAssertEqual(SBHSVCheckLogic.signed(-3),"-3") }
    func testPositiveGap() throws { XCTAssertEqual(SBHSVCheckLogic.gapTone(1),.positive) }
    func testNegativeGap() throws { XCTAssertEqual(SBHSVCheckLogic.gapTone(-1),.negative) }
    func testZeroGap() throws { XCTAssertEqual(SBHSVCheckLogic.gapTone(0),.neutral) }
    func testPositiveRange() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(2,9),.positive) }
    func testNegativeRange() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(-9,-2),.negative) }
    func testMixedRangeNotAllGreen() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(-2,9),.warning) }
    func testZeroToPositiveNotGuaranteedLead() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(0,9),.warning) }
    func testNegativeToZeroNotAllRed() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(-2,0),.warning) }
    func testConstantZeroRange() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(0,0),.neutral) }
    func testInvalidRangeWarning() throws { XCTAssertEqual(SBHSVCheckLogic.rangeTone(9,2),.warning) }
    func testSingleValueSpan() throws { XCTAssertEqual(SBHSVCheckLogic.span(7,7),"7") }
    func testRankRangeSpan() throws { XCTAssertEqual(SBHSVCheckLogic.span(7,9),"7 bis 9") }
    func testSignedSpan() throws { XCTAssertEqual(SBHSVCheckLogic.span(-2,9,signed:true),"-2 bis +9") }
    func testEmptyOptionsNotEquivalent() throws { XCTAssertFalse(SBHSVCheckLogic.equalOptions([])) }
    func testSingleOptionNotAllOutcomes() throws { XCTAssertFalse(SBHSVCheckLogic.equalOptions([projection()])) }
    func testEqualOptionsRecognized() throws { XCTAssertTrue(SBHSVCheckLogic.equalOptions([projection("1"),projection("X"),projection("2")])) }
    func testDifferentPointTotalsNotCollapsed() throws { XCTAssertFalse(SBHSVCheckLogic.equalOptions([projection("1"),projection("X",points:17)])) }
    func testDifferentGapsNotCollapsed() throws { XCTAssertFalse(SBHSVCheckLogic.equalOptions([projection("1"),projection("2",gap:9)])) }
    func testBestOutcomeGreen() throws { let a=projection("1");let b=projection("2",gap:9);XCTAssertEqual(SBHSVCheckLogic.optionTone(b,among:[a,b]),.positive) }
    func testBestSelectionIndependentOfOrder() throws { let a=projection("1");let b=projection("2",gap:9);XCTAssertEqual(SBHSVCheckLogic.optionTone(b,among:[b,a]),.positive) }
    func testPrimaryGapLossRed() throws { let a=projection("1");let b=projection("2",gap:9);XCTAssertEqual(SBHSVCheckLogic.optionTone(a,among:[a,b]),.negative) }
    func testSecondaryGapLossOrange() throws { let a=projection("1",g17:6);let b=projection("2");XCTAssertEqual(SBHSVCheckLogic.optionTone(a,among:[a,b]),.warning) }
    func testRankOnlyLossOrange() throws { let a=projection("1",worst:13);let b=projection("2");XCTAssertEqual(SBHSVCheckLogic.optionTone(a,among:[a,b]),.warning) }
    func testEquivalentOptionsGray() throws { let a=projection("1");let b=projection("X");XCTAssertEqual(SBHSVCheckLogic.optionTone(a,among:[a,b]),.neutral) }
    func testNoOptionsSafe() throws { XCTAssertEqual(SBHSVCheckLogic.optionTone(projection(),among:[]),.neutral) }
    func testOwnFixturePreserved() throws { XCTAssertEqual(SBHSVCheckLogic.own(input())?.id,1) }
    func testOwnFallbackFromStoredFixtures() throws { XCTAssertEqual(SBHSVCheckLogic.own(input(own:false))?.id,1) }
    func testOtherGamesEightOnce() throws { let g=SBHSVCheckLogic.others(input());XCTAssertEqual(g.count,8);XCTAssertEqual(Set(g.map(\.id)).count,8) }
    func testOwnDoesNotAppearTwice() throws { XCTAssertFalse(SBHSVCheckLogic.others(input()).contains{$0.involvesHSV}) }
    func testEmptyFixtureListSafe() throws { XCTAssertNil(SBHSVCheckLogic.own(input(fixtures:[])));XCTAssertTrue(SBHSVCheckLogic.others(input(fixtures:[])).isEmpty) }
    func testValidStoredBaseline() throws { XCTAssertTrue(SBHSVCheckLogic.consistent(try report(input()))) }
    func testWrongBaselineRejected() throws { XCTAssertFalse(SBHSVCheckLogic.consistent(try report(input(),baseline:projection()))) }
    func testArchiveAgeDoesNotRewriteStatus() throws { let value=try report(input());XCTAssertEqual(value.input.assembledAt,now);XCTAssertTrue(SBHSVCheckLogic.consistent(value)) }
    func testFormattingLeavesSnapshotByteIdentical() throws { let value=try report(input());let e=JSONEncoder();e.outputFormatting=[.sortedKeys];let before=try e.encode(value);_ = SBHSVCheckLogic.others(value.input);_ = SBHSVCheckLogic.consistent(value);for wish in value.wishes{for row in wish.variants{_ = SBHSVCheckLogic.optionTone(row,among:wish.variants)}};XCTAssertEqual(try e.encode(value),before) }
    func testNoFakeZeroScore() throws { XCTAssertNil(SBHSVCheckLogic.own(input())?.homeScore);XCTAssertNil(SBHSVCheckLogic.own(input())?.awayScore) }
    func testRoomForWideColumns() throws { XCTAssertGreaterThanOrEqual(SBHSVCheckLogic.wideMinimumWidth,540+420+16) }
    func testLabelsDoNotAffectPriority() throws { let a=projection("Heimsieg");let b=projection("Auswärtssieg");XCTAssertEqual(SBHSVCheckLogic.optionTone(a,among:[a,b]),.neutral) }
}
