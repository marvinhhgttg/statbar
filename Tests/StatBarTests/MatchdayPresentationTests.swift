import XCTest
@testable import StatBar

final class MatchdayPresentationTests: XCTestCase {
    private func match(_ status: String, home: Int = 0, away: Int = 0, clock: String = "") -> Match {
        Match(sport: .soccer, league: "ger.1", homeTeam: "Hamburger SV", awayTeam: "FC Bayern München",
            homeScore: home, awayScore: away, status: status, gameClock: clock, detail: "",
            homeLogo: nil, awayLogo: nil, kickoff: nil, gameURL: nil, homeColor: nil, awayColor: nil,
            espnEventID: "oldb:design-test", homeTeamID: nil, awayTeamID: nil, stage: nil)
    }
    func testMissingChangeIsNotZero() { XCTAssertEqual(MatchdayPresentation.signed(nil), "–") }
    func testPositiveChangeHasPlus() { XCTAssertEqual(MatchdayPresentation.signed(6), "+6") }
    func testNegativeChangeKeepsMinus() { XCTAssertEqual(MatchdayPresentation.signed(-3), "-3") }
    func testZeroIsNeutral() { XCTAssertEqual(MatchdayPresentation.signed(0), "0") }
    func testUnknownScoreDoesNotInventZeroZero() { XCTAssertEqual(MatchdayPresentation.score(match("unknown")), "– : –") }
    func testReportedZeroZeroCanBeShown() { XCTAssertEqual(MatchdayPresentation.score(match("reported")), "0 : 0") }
    func testHomeScoreRemainsOnLeft() { XCTAssertEqual(MatchdayPresentation.score(match("final", home: 2, away: 1)), "2 : 1") }
    func testUnconfirmedStatusDoesNotBecomeLive() { XCTAssertEqual(MatchdayPresentation.state(match("reported", clock: "89:59")), "Gemeldeter Stand") }
    func testUnknownStateIsExplicit() { XCTAssertEqual(MatchdayPresentation.state(match("unknown")), "Status offen") }
    func testFinishedLabelIsGerman() { XCTAssertEqual(MatchdayPresentation.state(match("final")), "Beendet") }
    func testMissingKickoffDoesNotUseUnverifiedClock() { XCTAssertEqual(MatchdayPresentation.state(match("pre", clock: "07:00")), "Termin offen") }
    func testGermanSectionIconsAreStable() {
        XCTAssertEqual(MatchdayPresentation.sectionSymbol("Meine Vereine"), "star")
        XCTAssertEqual(MatchdayPresentation.sectionSymbol("Benachrichtigungen"), "bell")
        XCTAssertEqual(MatchdayPresentation.sectionSymbol("Darstellung"), "rectangle.topthird.inset.filled")
    }
    func testUnknownSectionUsesNeutralIcon() { XCTAssertEqual(MatchdayPresentation.sectionSymbol("Weitere Optionen"), "slider.horizontal.3") }
    func testCornerRadiiHaveConsistentHierarchy() {
        XCTAssertGreaterThan(Theme.Radius.row, 0)
        XCTAssertGreaterThanOrEqual(Theme.Radius.card, Theme.Radius.row)
        XCTAssertGreaterThanOrEqual(Theme.Radius.popup, Theme.Radius.card)
    }
}
