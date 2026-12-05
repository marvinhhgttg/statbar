import Foundation
import XCTest
@testable import StatBar

final class SBCompetitionFilterTests: XCTestCase {
    private func pin(_ id: Int, _ league: String) -> PinnedGame {
        let match = Match(sport: .soccer, league: league, homeTeam: "Team \(id)", awayTeam: "Gegner",
            homeScore: 0, awayScore: 0, status: "pre", gameClock: "", detail: "",
            homeLogo: nil, awayLogo: nil, kickoff: nil, gameURL: nil, homeColor: nil, awayColor: nil,
            espnEventID: "oldb:\(id)", homeTeamID: nil, awayTeamID: nil, stage: nil)
        return PinnedGame(match: match, finishedSeenAt: nil)
    }
    func testAllKeepsOrderAndContent() {
        let pins = [pin(1,"ger.2"), pin(2,"ger.1")]
        XCTAssertEqual(SBCompetitionFilterLogic.filtered(pins, leagueID: nil), pins)
    }
    func testSingleCompetitionOnly() {
        let pins = [pin(1,"ger.2"), pin(2,"ger.1"), pin(3,"ger.2")]
        XCTAssertEqual(SBCompetitionFilterLogic.filtered(pins, leagueID: "ger.2").map(\.id), ["oldb:1","oldb:3"])
    }
    func testMensAndWomensCupsStaySeparate() {
        let pins = [pin(1,"ger.dfb"), pin(2,"ger.dfb.w")]
        XCTAssertEqual(SBCompetitionFilterLogic.filtered(pins, leagueID: "ger.dfb.w").map(\.id), ["oldb:2"])
    }
    func testWomensLeagueDoesNotIncludeMensLeague() {
        XCTAssertTrue(SBCompetitionFilterLogic.filtered([pin(1,"ger.1")], leagueID: "ger.1.w").isEmpty)
    }
    func testFilterRunsBeforeCompactLimit() {
        let pins = (1...4).map { pin($0,"ger.1") } + [pin(5,"ger.2"),pin(6,"ger.2")]
        XCTAssertEqual(SBCompetitionFilterLogic.preview(pins, leagueID: "ger.2", limit: 4).map(\.id), ["oldb:5","oldb:6"])
    }
    func testCompactLimitStillFour() {
        let pins = (1...9).map { pin($0,"ger.1") }
        XCTAssertEqual(SBCompetitionFilterLogic.preview(pins, leagueID: nil, limit: 4).count,4)
    }
    func testLargeViewNotLimited() {
        let pins = (1...9).map { pin($0,"ger.1") }
        XCTAssertEqual(SBCompetitionFilterLogic.preview(pins, leagueID: nil, limit: nil),pins)
    }
    func testNoMatchingPinsDoesNotFallBackToOtherLeagues() {
        XCTAssertTrue(SBCompetitionFilterLogic.preview([pin(1,"ger.1")], leagueID: "ger.2", limit: 4).isEmpty)
    }
    func testFilteringDoesNotMutateSource() {
        let pins = [pin(1,"ger.1"),pin(2,"ger.2")]; let before = pins
        _ = SBCompetitionFilterLogic.filtered(pins, leagueID: "ger.2"); XCTAssertEqual(pins,before)
    }
    func testEmptyPinsRemainEmpty() { XCTAssertTrue(SBCompetitionFilterLogic.filtered([], leagueID: nil).isEmpty) }
    func testZeroPreviewLimit() { XCTAssertTrue(SBCompetitionFilterLogic.preview([pin(1,"ger.1")], leagueID: nil, limit: 0).isEmpty) }
    func testNegativePreviewLimit() { XCTAssertTrue(SBCompetitionFilterLogic.preview([pin(1,"ger.1")], leagueID: nil, limit: -1).isEmpty) }
    func testCountsReferToWholeFilteredSet() {
        let pins = (1...9).map { pin($0,"ger.2") }
        XCTAssertEqual(SBCompetitionFilterLogic.count(pins, leagueID: "ger.2"),9)
    }
    func testUnknownSavedCompetitionCanStillBeFiltered() {
        XCTAssertEqual(SBCompetitionFilterLogic.filtered([pin(1,"archive")], leagueID: "archive").count,1)
    }
    func testEnableAddsOnlyChosenCompetition() {
        XCTAssertEqual(SBCompetitionFilterLogic.changedEnabled(["a"], id:"b", on:true, supported:["a","b"]),["a","b"])
    }
    func testPauseRemovesOnlyChosenCompetition() {
        XCTAssertEqual(SBCompetitionFilterLogic.changedEnabled(["a","b"], id:"a", on:false, supported:["a","b"]),["b"])
    }
    func testLastEnabledCompetitionCannotBePaused() {
        XCTAssertEqual(SBCompetitionFilterLogic.changedEnabled(["a"], id:"a", on:false, supported:["a","b"]),["a"])
    }
    func testUnknownCompetitionCannotBeEnabled() {
        XCTAssertEqual(SBCompetitionFilterLogic.changedEnabled(["a"], id:"x", on:true, supported:["a","b"]),["a"])
    }
    func testPauseAlreadyPausedIsNoChange() {
        XCTAssertEqual(SBCompetitionFilterLogic.changedEnabled(["a"], id:"b", on:false, supported:["a","b"]),["a"])
    }
    func testKnownShortLabels() {
        XCTAssertEqual(SBCompetitionFilterLogic.shortName("ger.dfb.w", fallback:"x"),"Pokal F")
        XCTAssertEqual(SBCompetitionFilterLogic.shortName("ger.dfb", fallback:"x"),"Pokal M")
    }
    func testUnknownLabelUsesCatalogName() { XCTAssertEqual(SBCompetitionFilterLogic.shortName("x", fallback:"Archiv"),"Archiv") }
    @MainActor func testPinFilterPersistsSeparately() async {
        let suite = "StatBar.FilterTests." + UUID().uuidString; let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        defaults.set("unchanged",forKey:"StatBarManualFocusMatchID")
        defaults.set(["saved-pin"],forKey:"StatBar.MultiPins.v1")
        let filters = SBCompetitionFilters(defaults:defaults); filters.pinLeagueID = "ger.2"
        XCTAssertEqual(SBCompetitionFilters(defaults:defaults).pinLeagueID,"ger.2")
        XCTAssertEqual(defaults.string(forKey:"StatBarManualFocusMatchID"),"unchanged")
        XCTAssertEqual(defaults.stringArray(forKey:"StatBar.MultiPins.v1"),["saved-pin"])
        filters.pinLeagueID = nil; XCTAssertNil(defaults.string(forKey:SBCompetitionFilters.key))
    }
    @MainActor func testRemovedUnknownScopeResetsToAll() async {
        let suite = "StatBar.FilterTests." + UUID().uuidString; let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let filters = SBCompetitionFilters(defaults:defaults); filters.pinLeagueID = "archive"
        filters.sanitizePinScope(["ger.1"]); XCTAssertNil(filters.pinLeagueID)
    }
    @MainActor func testKnownZeroPinScopeIsKept() async {
        let suite = "StatBar.FilterTests." + UUID().uuidString; let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let filters = SBCompetitionFilters(defaults:defaults); filters.pinLeagueID = "ger.2"
        filters.sanitizePinScope(["ger.1","ger.2"]); XCTAssertEqual(filters.pinLeagueID,"ger.2")
    }
}
