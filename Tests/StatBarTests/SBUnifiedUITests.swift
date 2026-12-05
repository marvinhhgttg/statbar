import Foundation
import XCTest
@testable import StatBar

final class SBUnifiedUITests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func game(_ id: Int, date: Double? = nil, league: String = "ger.1", status: String = "pre", home: String = "Heim", away: String = "Gast", score: Int = 0) -> Match {
        Match(sport: .soccer, league: league, homeTeam: home, awayTeam: away,
            homeScore: score, awayScore: 0, status: status, gameClock: "", detail: "",
            homeLogo: nil, awayLogo: nil, kickoff: date.map { Date(timeIntervalSince1970: $0) }, gameURL: nil,
            homeColor: nil, awayColor: nil, espnEventID: "oldb:\(id)", homeTeamID: nil, awayTeamID: nil, stage: nil)
    }
    private func filter(_ games: [Match], league: String? = nil, period: SBUnifiedPeriod = .all, query: String = "") -> [Match] {
        SBUnifiedLogic.filtered(games, leagueID: league, period: period, query: query, now: now)
    }
    func testThreePrimarySections() { XCTAssertEqual(SBUnifiedSection.allCases.count,3) }
    func testPrimarySectionNames() { XCTAssertEqual(SBUnifiedSection.allCases.map(\.title),["Mein HSV","Spiele","Tabellen"]) }
    func testPrimarySectionIDsUnique() { XCTAssertEqual(Set(SBUnifiedSection.allCases.map(\.id)).count,3) }
    func testThreeGamesModes() { XCTAssertEqual(SBUnifiedGamesMode.allCases.count,3) }
    func testGamesModeNames() { XCTAssertEqual(SBUnifiedGamesMode.allCases.map(\.title),["Angeheftet","Alle Spiele","Meine Vereine"]) }
    func testModeIDsUnique() { XCTAssertEqual(Set(SBUnifiedGamesMode.allCases.map(\.id)).count,3) }
    func testPeriodsIDsUnique() { XCTAssertEqual(Set(SBUnifiedPeriod.allCases.map(\.id)).count,SBUnifiedPeriod.allCases.count) }
    func testPinsDefaultIncludesFinished() { XCTAssertEqual(SBUnifiedLogic.defaultPeriod(.pinned),.all) }
    func testAllGamesDefaultKeepsStartedGames() { XCTAssertEqual(SBUnifiedLogic.defaultPeriod(.all),.open) }
    func testClubsDefaultKeepsStartedGames() { XCTAssertEqual(SBUnifiedLogic.defaultPeriod(.clubs),.open) }
    func testBundesligaTableAccepted() { XCTAssertEqual(SBUnifiedLogic.tableLeague("ger.1"),"ger.1") }
    func testSecondDivisionTableAccepted() { XCTAssertEqual(SBUnifiedLogic.tableLeague("ger.2"),"ger.2") }
    func testWomenTableAccepted() { XCTAssertEqual(SBUnifiedLogic.tableLeague("ger.1.w"),"ger.1.w") }
    func testMenCupNeverUsedAsLeagueTable() { XCTAssertEqual(SBUnifiedLogic.tableLeague("ger.dfb"),"ger.1") }
    func testWomenCupNeverUsedAsLeagueTable() { XCTAssertEqual(SBUnifiedLogic.tableLeague("ger.dfb.w"),"ger.1") }
    func testUnknownTableFallsBackExplicitly() { XCTAssertEqual(SBUnifiedLogic.tableLeague("unknown"),"ger.1") }
    func testEmptySort() { XCTAssertTrue(SBUnifiedLogic.ordered([]).isEmpty) }
    func testChronologicalSort() { XCTAssertEqual(SBUnifiedLogic.ordered([game(1,date:300),game(2,date:100)]).map(\.matchID),["oldb:2","oldb:1"]) }
    func testUnknownDateLast() { XCTAssertEqual(SBUnifiedLogic.ordered([game(1),game(2,date:100)]).map(\.matchID),["oldb:2","oldb:1"]) }
    func testKnownDistantFutureBeforeUnknown() { XCTAssertEqual(SBUnifiedLogic.ordered([game(1),game(2,date:Date.distantFuture.timeIntervalSince1970)]).map(\.matchID),["oldb:2","oldb:1"]) }
    func testEqualDatesStable() { XCTAssertEqual(SBUnifiedLogic.ordered([game(2,date:100),game(1,date:100)]).map(\.matchID),["oldb:2","oldb:1"]) }
    func testUnknownDatesStable() { XCTAssertEqual(SBUnifiedLogic.ordered([game(2),game(1)]).map(\.matchID),["oldb:2","oldb:1"]) }
    func testSortingDoesNotEditInput() { let games=[game(1,date:200),game(2,date:100)];let original=games;_=SBUnifiedLogic.ordered(games);XCTAssertEqual(games,original) }
    func testFilterEmptyIsEmpty() { XCTAssertTrue(filter([]).isEmpty) }
    func testAllCompetitionFilterKeepsBothCups() { XCTAssertEqual(filter([game(1,league:"ger.dfb"),game(2,league:"ger.dfb.w")]).count,2) }
    func testMenAndWomenCupsRemainSeparate() { XCTAssertEqual(filter([game(1,league:"ger.dfb"),game(2,league:"ger.dfb.w")],league:"ger.dfb.w").map(\.matchID),["oldb:2"]) }
    func testFilterOnlyChosenCompetition() { XCTAssertEqual(filter([game(1),game(2,league:"ger.2")],league:"ger.2").map(\.matchID),["oldb:2"]) }
    func testHomeTeamSearch() { XCTAssertEqual(filter([game(1,home:"Hamburger SV"),game(2)],query:"Hamburger").map(\.matchID),["oldb:1"]) }
    func testAwayTeamSearch() { XCTAssertEqual(filter([game(1,away:"Hamburger SV"),game(2)],query:"Hamburger").map(\.matchID),["oldb:1"]) }
    func testSearchIgnoresCase() { XCTAssertEqual(filter([game(1,home:"Hamburger SV")],query:"HAMBURGER").count,1) }
    func testSearchTrimsWhitespace() { XCTAssertEqual(filter([game(1,home:"Hamburger SV")],query:" Hamburger ").count,1) }
    func testBlankSearchKeepsGames() { XCTAssertEqual(filter([game(1),game(2)],query:"  \n ").count,2) }
    func testNoSearchMatchIsHonestEmpty() { XCTAssertTrue(filter([game(1)],query:"zzzzzz").isEmpty) }
    func testAllPeriodKeepsFinishedAndUnfinished() { XCTAssertEqual(filter([game(1),game(2,status:"final")]).count,2) }
    func testOpenPeriodExcludesFinal() { XCTAssertEqual(filter([game(1),game(2,status:"final")],period:.open).map(\.matchID),["oldb:1"]) }
    func testOpenPeriodKeepsStartedUnknown() { XCTAssertEqual(filter([game(1,date:now.timeIntervalSince1970-600)],period:.open).count,1) }
    func testUpcomingExcludesPastSchedule() { XCTAssertTrue(filter([game(1,date:now.timeIntervalSince1970-600)],period:.upcoming).isEmpty) }
    func testUpcomingKeepsUnknownDate() { XCTAssertEqual(filter([game(1)],period:.upcoming).count,1) }
    func testUpcomingKeepsFuture() { XCTAssertEqual(filter([game(1,date:now.timeIntervalSince1970+600)],period:.upcoming).count,1) }
    func testUpcomingExcludesFinalEvenWithFutureDate() { XCTAssertTrue(filter([game(1,date:now.timeIntervalSince1970+600,status:"final")],period:.upcoming).isEmpty) }
    func testFinishedPeriodExcludesPre() { XCTAssertEqual(filter([game(1),game(2,status:"final")],period:.finished).map(\.matchID),["oldb:2"]) }
    func testTodayExcludesUnknown() { XCTAssertTrue(filter([game(1)],period:.today).isEmpty) }
    func testTodayKeepsSameDate() { XCTAssertEqual(filter([game(1,date:now.timeIntervalSince1970)],period:.today).count,1) }
    func testTodayExcludesAnotherDate() { XCTAssertTrue(filter([game(1,date:now.timeIntervalSince1970-172800)],period:.today).isEmpty) }
    func testCombinedFiltersAreIntersection() { XCTAssertEqual(filter([game(1,league:"ger.2",home:"Hamburger SV"),game(2,home:"Hamburger SV"),game(3,league:"ger.2")],league:"ger.2",query:"Hamburger").map(\.matchID),["oldb:1"]) }
    func testFilterDoesNotChangeSourceGames() { let games=[game(1),game(2,league:"ger.2")];let original=games;_=filter(games,league:"ger.2");XCTAssertEqual(games,original) }
    func testMergeEmpty() { XCTAssertTrue(SBUnifiedLogic.merged([],updates:[]).isEmpty) }
    func testMergeAddsNewGame() { XCTAssertEqual(SBUnifiedLogic.merged([game(1)],updates:[game(2)]).count,2) }
    func testMergeReplacesSameIdentity() { let result=SBUnifiedLogic.merged([game(1,score:1)],updates:[game(1,score:2)]);XCTAssertEqual(result.count,1);XCTAssertEqual(result[0].homeScore,2) }
    func testMergeDistinguishesCompetition() { XCTAssertEqual(SBUnifiedLogic.merged([game(1)],updates:[game(1,league:"ger.2")]).count,2) }
    func testMergeKeepsStablePosition() { XCTAssertEqual(SBUnifiedLogic.merged([game(1),game(2)],updates:[game(1,score:2)]).map(\.matchID),["oldb:1","oldb:2"]) }
    func testMergeLastUpdateWins() { XCTAssertEqual(SBUnifiedLogic.merged([],updates:[game(1,score:1),game(1,score:2)])[0].homeScore,2) }
    func testMissingScoreIsNotInvented() { XCTAssertEqual(MatchdayPresentation.score(game(1)),"– : –") }
    func testLabelsDoNotClaimLive() { XCTAssertFalse(MatchBoardLogic.state(game(1)).contains("Live bestätigt")) }
}
