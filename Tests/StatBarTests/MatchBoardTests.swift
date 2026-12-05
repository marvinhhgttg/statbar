import XCTest
@testable import StatBar

final class MatchBoardTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func match(_ id: Int = 1, status: String = "pre", kickoff: Date? = nil,
                       home: String = "Hamburger SV", away: String = "FC Bayern München", detail: String = "") -> Match {
        Match(sport: .soccer, league: "ger.1", homeTeam: home, awayTeam: away,
            homeScore: 0, awayScore: 0, status: status, gameClock: "", detail: detail,
            homeLogo: nil, awayLogo: nil, kickoff: kickoff, gameURL: nil, homeColor: nil,
            awayColor: nil, espnEventID: "oldb:\(id)", homeTeamID: "1", awayTeamID: "2", stage: nil)
    }
    func testRotationEmpty() { XCTAssertNil(MatchBoardLogic.nextID(ids: [], current: nil)) }
    func testRotationWraps() { XCTAssertEqual(MatchBoardLogic.nextID(ids: ["a", "b"], current: "b"), "a") }
    func testRotationMissingSelectionUsesFirst() { XCTAssertEqual(MatchBoardLogic.nextID(ids: ["a", "b"], current: "x"), "a") }
    func testRotationAdvancesOneStep() { XCTAssertEqual(MatchBoardLogic.nextID(ids: ["a", "b", "c"], current: "a"), "b") }
    func testDisabledCleanupKeepsOldFinal() {
        let pins = [PinnedGame(match: match(status: "final"), finishedSeenAt: now.addingTimeInterval(-3600))]
        XCTAssertEqual(MatchBoardLogic.clean(pins, now: now, enabled: false, minutes: 10).count, 1)
    }
    func testCleanupKeepsRecentFinal() {
        let pins = [PinnedGame(match: match(status: "final"), finishedSeenAt: now.addingTimeInterval(-60))]
        XCTAssertEqual(MatchBoardLogic.clean(pins, now: now, enabled: true, minutes: 10).count, 1)
    }
    func testCleanupRemovesExpiredFinalOnly() {
        let pins = [PinnedGame(match: match(status: "final"), finishedSeenAt: now.addingTimeInterval(-600)),
                    PinnedGame(match: match(2, status: "pre"), finishedSeenAt: nil)]
        XCTAssertEqual(MatchBoardLogic.clean(pins, now: now, enabled: true, minutes: 10).map(\.id), ["oldb:2"])
    }
    func testFinalWithoutObservationTimeIsNotInventedExpired() {
        let pins = [PinnedGame(match: match(status: "final"), finishedSeenAt: nil)]
        XCTAssertEqual(MatchBoardLogic.clean(pins, now: now, enabled: true, minutes: 10).count, 1)
    }
    func testUnknownIsNotDisplayedAsZeroZero() { XCTAssertEqual(MatchBoardLogic.label(match(status: "unknown")), "Stand offen") }
    func testReportedZeroZeroCanBeDisplayed() { XCTAssertEqual(MatchBoardLogic.label(match(status: "reported")), "0:0") }
    func testUpcomingWithNoTimeDoesNotInventTime() { XCTAssertEqual(MatchBoardLogic.label(match()), "Termin offen") }
    func testReportedStateDoesNotClaimConfirmedLive() {
        let text = MatchBoardLogic.state(match(status: "reported"))
        XCTAssertTrue(text.contains("unbestätigt"))
    }
    func testSourceUpdateExtractsOnlyTimestamp() {
        let text = "Daten OpenLigaDB · Quellenstand 2026-11-29T12:30:00 · Live-Status nicht bestätigt"
        XCTAssertEqual(MatchBoardLogic.sourceUpdate(match(detail: text)), "2026-11-29T12:30:00")
    }
    func testMissingSourceUpdateStaysNil() { XCTAssertNil(MatchBoardLogic.sourceUpdate(match())) }
    func testCalendarUsesStableUIDAndDeduplicates() {
        let game = match(kickoff: now.addingTimeInterval(3600))
        let text = MatchCalendarExport.calendar(matches: [game, game], now: now)
        XCTAssertEqual(text.components(separatedBy: "BEGIN:VEVENT").count - 1, 1)
        XCTAssertTrue(text.contains("UID:oldb:1@statbar.local"))
    }
    func testCalendarSkipsPastFinalAndUnknownDates() {
        let games = [match(1, kickoff: now.addingTimeInterval(-60)),
                     match(2, status: "final", kickoff: now.addingTimeInterval(3600)), match(3)]
        XCTAssertFalse(MatchCalendarExport.calendar(matches: games, now: now).contains("BEGIN:VEVENT"))
    }
    func testCalendarUTCFormatting() {
        XCTAssertEqual(MatchCalendarExport.stamp(Date(timeIntervalSince1970: 0)), "19700101T000000Z")
    }
    func testCalendarEscapesText() {
        XCTAssertEqual(MatchCalendarExport.escape("A,B;C\\D\nE"), "A\\,B\\;C\\\\D\\nE")
    }
    func testCalendarNormalizesCRLF() { XCTAssertEqual(MatchCalendarExport.escape("A\r\nB"), "A\\nB") }
    func testFoldingASCIIStaysWithin75Octets() {
        let raw = "DESCRIPTION:" + String(repeating: "x", count: 250)
        let folded = MatchCalendarExport.folded(raw)
        for line in folded.components(separatedBy: "\r\n") { XCTAssertLessThanOrEqual(line.utf8.count, 75) }
        XCTAssertEqual(folded.replacingOccurrences(of: "\r\n ", with: ""), raw)
    }
    func testFoldingUnicodeDoesNotCorruptUTF8() {
        let raw = "SUMMARY:" + String(repeating: "Köln München Breiðablik ", count: 20)
        let folded = MatchCalendarExport.folded(raw)
        for line in folded.components(separatedBy: "\r\n") { XCTAssertLessThanOrEqual(line.utf8.count, 75) }
        XCTAssertEqual(folded.replacingOccurrences(of: "\r\n ", with: ""), raw)
    }
    func testCalendarPlanningBlockIsTwoHoursAndTentative() {
        let start = now.addingTimeInterval(3600)
        let text = MatchCalendarExport.calendar(matches: [match(kickoff: start)], now: now)
        XCTAssertTrue(text.contains("DTSTART:" + MatchCalendarExport.stamp(start)))
        XCTAssertTrue(text.contains("DTEND:" + MatchCalendarExport.stamp(start.addingTimeInterval(7200))))
        XCTAssertTrue(text.contains("STATUS:TENTATIVE"))
        XCTAssertTrue(text.replacingOccurrences(of: "\r\n ", with: "").contains("keine bestätigte Spieldauer"))
    }
    func testCalendarTeamNameCannotInjectAnotherEvent() {
        let text = MatchCalendarExport.calendar(matches: [match(kickoff: now.addingTimeInterval(3600), home: "A\nBEGIN:VEVENT")], now: now)
        XCTAssertEqual(text.components(separatedBy: "\r\nBEGIN:VEVENT\r\n").count - 1, 1)
        XCTAssertTrue(text.contains("A\\nBEGIN:VEVENT"))
    }
    func testDefaultConfigurationDoesNotRotateOrRemovePins() {
        let config = BoardConfiguration()
        XCTAssertFalse(config.rotate)
        XCTAssertFalse(config.cleanupFinished)
        XCTAssertTrue(config.notchEnabled)
    }
    func testConfigurationRoundTrip() throws {
        var config = BoardConfiguration()
        config.notchWidth = 140
        config.rotate = true
        XCTAssertEqual(try JSONDecoder().decode(BoardConfiguration.self, from: JSONEncoder().encode(config)), config)
    }
    func testPinsRoundTripWithFinalObservation() throws {
        let pins = [PinnedGame(match: match(status: "final"), finishedSeenAt: now)]
        XCTAssertEqual(try JSONDecoder().decode([PinnedGame].self, from: JSONEncoder().encode(pins)), pins)
    }
}
