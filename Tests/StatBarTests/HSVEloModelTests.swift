import XCTest
@testable import StatBar

final class HSVEloModelTests: XCTestCase {
    private func match(_ id: Int, _ season: Int, _ tier: Int, _ home: String, _ away: String, _ hg: Int?, _ ag: Int?, day: Int) -> HSVEloMatch {
        HSVEloMatch(id: id, season: season, tier: tier, home: home, away: away,
            kickoff: Date(timeIntervalSince1970: Double(season - 1970) * 31_557_600 + Double(day) * 86_400),
            homeGoals: hg, awayGoals: ag, finished: hg != nil)
    }

    func testProbabilitiesSumToOneAndFavourHome() {
        let cal = HSVEloCalibration(scale: 185, drawWidth: 0.55, samples: 0)
        let p = HSVEloModel.probabilities(eloDifference: HSVEloModel.homeAdvantage, calibration: cal)
        XCTAssertEqual(p.home + p.draw + p.away, 1, accuracy: 1e-9)
        XCTAssertGreaterThan(p.home, p.away)
        XCTAssertGreaterThan(p.draw, 0.2)
    }

    func testLargerGapMeansClearerFavourite() {
        let cal = HSVEloCalibration(scale: 185, drawWidth: 0.55, samples: 0)
        let small = HSVEloModel.probabilities(eloDifference: 50, calibration: cal)
        let large = HSVEloModel.probabilities(eloDifference: 300, calibration: cal)
        XCTAssertGreaterThan(large.home, small.home)
        XCTAssertLessThan(large.away, small.away)
    }

    func testWinnerGainsLoserLosesSameAmount() {
        let model = HSVEloModel.build([match(1, 2026, 1, "A", "B", 2, 0, day: 1)], currentSeason: 2026)
        let a = model.rating("A")!, b = model.rating("B")!
        XCTAssertGreaterThan(a, b)
        XCTAssertEqual(a + b, 2 * (1600 - 60), accuracy: 1e-9)
    }

    func testMarginMultiplier() {
        XCTAssertEqual(HSVEloModel.marginMultiplier(0), 1)
        XCTAssertEqual(HSVEloModel.marginMultiplier(1), 1)
        XCTAssertEqual(HSVEloModel.marginMultiplier(2), 1.5)
        XCTAssertEqual(HSVEloModel.marginMultiplier(5), 2)
    }

    func testPromotedTeamKeepsStrengthAcrossLeagues() {
        var games: [HSVEloMatch] = []
        for i in 0..<10 { games.append(match(i, 2025, 2, "Aufsteiger", "Zweitligist", 3, 0, day: i)) }
        games.append(match(100, 2026, 1, "Aufsteiger", "Erstligist", nil, nil, day: 1))
        let model = HSVEloModel.build(games, currentSeason: 2026)
        // Starke Zweitliga-Saison: höher als der Zweitliga-Anker, aber zur Erstliga-Mitte hin gezogen
        XCTAssertGreaterThan(model.rating("Aufsteiger")!, HSVEloModel.anchor[2]!)
        XCTAssertNil(model.rating("Unbekannt"))
    }

    func testCalibrationFallbackWithFewSamples() {
        let cal = HSVEloModel.calibrate([(dr: 10, outcome: 0)])
        XCTAssertEqual(cal.scale, 170); XCTAssertEqual(cal.drawWidth, 0.62)
    }

    func testCurrentSeasonNotUsedForCalibration() {
        let model = HSVEloModel.build([match(1, 2026, 1, "A", "B", 1, 1, day: 1)], currentSeason: 2026)
        XCTAssertEqual(model.calibration.samples, 0)
    }

    func testHSVPerspective() {
        let p = HSVEloProbabilities(home: 0.5, draw: 0.3, away: 0.2)
        XCTAssertEqual(p.perspective(homeTeam: false).win, 0.2)
        XCTAssertEqual(p.perspective(homeTeam: false).loss, 0.5)
    }

    func testLenientDecodingSkipsBrokenEntries() throws {
        let json = #"[{"matchID":1,"matchDateTimeUTC":"2026-08-29T16:30:00Z","matchIsFinished":true,"team1":{"teamName":"A"},"team2":{"teamName":"B"},"matchResults":[{"resultTypeID":2,"pointsTeam1":2,"pointsTeam2":1}]},{"matchID":2,"team1":null}]"#
        let raw = try JSONDecoder().decode([HSVEloLenient<HSVEloRawMatch>].self, from: Data(json.utf8)).compactMap(\.value)
        let parsed = HSVEloService.parse(raw, season: 2026, tier: 1)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed.first?.homeGoals, 2)
        XCTAssertTrue(parsed.first?.finished ?? false)
    }
}
