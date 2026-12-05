import AppKit
import Foundation
import XCTest
@testable import StatBar

final class SBHSVNowTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func data(id: Int = 1, finished: Bool = false, live: Bool = false,
                      score: (Int, Int)? = nil, future: Bool = false,
                      reported: HSVSimOutcome? = nil, age: Double = 0,
                      duplicate: Bool = false) -> HSVFanData {
        let names = (0..<18).map { $0 == 0 ? "Hamburger SV" : "Verein \($0)" }
        var points = (0..<18).map { 30 - $0 }
        var fixtures = (0..<9).map { index in
            HSVFixture(id: index + 1, home: names[index * 2], away: names[index * 2 + 1],
                kickoff: now.addingTimeInterval(3600), finished: false,
                homeScore: nil, awayScore: nil, round: 12, sourceUpdate: nil)
        }
        let index = id - 1
        let chosen = score.map { $0.0 == $0.1 ? HSVSimOutcome.draw : ($0.0 > $0.1 ? .home : .away) }
        if finished || (live && reported != nil) {
            if let chosen {
                points[index * 2] += chosen.homePoints
                points[index * 2 + 1] += chosen.awayPoints
            }
        }
        fixtures[index] = HSVFixture(id: id, home: names[index * 2], away: names[index * 2 + 1],
            kickoff: now.addingTimeInterval(future ? 3600 : -1800), finished: finished,
            homeScore: score?.0, awayScore: score?.1, round: 12, sourceUpdate: nil)
        if duplicate { fixtures.append(fixtures[index]) }
        let ordered = names.indices.sorted { points[$0] == points[$1] ? $0 < $1 : points[$0] > points[$1] }
        let table = ordered.enumerated().map { rank, team in
            HSVTableTeam(name: names[team], points: points[team], played: 12, goalDifference: 0, rank: rank + 1)
        }
        let date = now.addingTimeInterval(-age)
        return HSVFanData(HSVSimSnapshot(season: 2026, table: table, fixtures: fixtures,
            assembledAt: date, tableNetwork: date, gamesNetwork: date, liveBasis: live,
            liveDefaults: reported.map { [id: $0] } ?? [:]))
    }
    private func game(_ data: HSVFanData, _ id: Int = 1) -> HSVFixture { data.fixtures.first { $0.id == id }! }
    private func evaluate(_ data: HSVFanData, _ id: Int = 1) throws -> SBHSVNowEvaluation {
        try SBHSVNowLogic.evaluate(data, game: game(data, id), now: now)
    }
    func testUpcomingHasNoInventedSelectedOutcome() throws {
        let value = try evaluate(data(future: true))
        XCTAssertEqual(value.phase, .scheduled)
        XCTAssertNil(value.selected)
        XCTAssertNil(value.current)
        XCTAssertEqual(value.variants.count, 3)
    }
    func testFutureHsvWinAddsExactlyThree() throws {
        let source = data(future: true)
        let row = try evaluate(source).variants[HSVSimOutcome.home.rawValue]
        XCTAssertEqual(row.hsvPoints, source.own!.points + 3)
    }
    func testReportedWinDoesNotAddPointsTwice() throws {
        let source = data(live: true, score: (1, 0), reported: .home)
        let current = try XCTUnwrap(try evaluate(source).current)
        XCTAssertEqual(current, try HSVAnalysisMath.projection(table: source.table, label: current.label))
    }
    func testReplacingReportedWinWithDrawRemovesOldContribution() throws {
        let source = data(live: true, score: (1, 0), reported: .home)
        XCTAssertEqual(try evaluate(source).variants[HSVSimOutcome.draw.rawValue].hsvPoints, source.own!.points - 2)
    }
    func testFinishedWinDoesNotAddPointsTwice() throws {
        let source = data(finished: true, score: (2, 0))
        let current = try XCTUnwrap(try evaluate(source).current)
        XCTAssertEqual(current, try HSVAnalysisMath.projection(table: source.table, label: current.label))
    }
    func testReplacingFinishedWinWithLossRemovesThree() throws {
        let source = data(finished: true, score: (2, 0))
        XCTAssertEqual(try evaluate(source).variants[HSVSimOutcome.away.rawValue].hsvPoints, source.own!.points - 3)
    }
    func testEveryFinishedGameReconstructsCurrentBaseline() throws {
        for id in 1...9 {
            let source = data(id: id, finished: true, score: (0, 0))
            let current = try XCTUnwrap(try evaluate(source, id).current)
            XCTAssertEqual(current, try HSVAnalysisMath.projection(table: source.table, label: current.label))
        }
    }
    func testReportedZeroZeroIsRetained() throws {
        let source = data(live: true, score: (0, 0), reported: .draw)
        XCTAssertEqual(try evaluate(source).selected, .draw)
        XCTAssertEqual(try evaluate(source).phase, .reported)
    }
    func testStartedWithoutScoreIsNotRated() {
        XCTAssertThrowsError(try evaluate(data()))
    }
    func testScoreWithoutMatchingReportedDefaultIsNotRated() {
        XCTAssertThrowsError(try evaluate(data(live: true, score: (1, 0))))
        XCTAssertThrowsError(try evaluate(data(live: true, score: (1, 0), reported: .draw)))
    }
    func testFutureScoreIsRejected() {
        XCTAssertThrowsError(try evaluate(data(live: true, score: (1, 0), future: true, reported: .home)))
    }
    func testFutureFinishedContradictionRejected() {
        XCTAssertThrowsError(try evaluate(data(finished: true, score: (1, 0), future: true)))
    }
    func testMissingFinishedScoreIsNotZeroZero() {
        XCTAssertThrowsError(try evaluate(data(finished: true)))
    }
    func testNegativeScoreRejected() {
        XCTAssertThrowsError(try evaluate(data(finished: true, score: (-1, 0))))
    }
    func testStaleDataCannotProduceCurrentRating() {
        XCTAssertThrowsError(try evaluate(data(future: true, age: 181)))
    }
    func testDuplicateFixtureIdsRejected() {
        XCTAssertThrowsError(try evaluate(data(future: true, duplicate: true)))
    }
    func testForeignFixtureRejected() {
        let source = data(future: true)
        let other = HSVFixture(id: 999, home: "Hamburger SV", away: "Verein 1", kickoff: now, finished: false, homeScore: nil, awayScore: nil, round: 12, sourceUpdate: nil)
        XCTAssertThrowsError(try SBHSVNowLogic.evaluate(source, game: other, now: now))
    }
    func testHsvAlwaysFirstAndAllGamesRemainVisible() {
        let source = data(id: 2, live: true, score: (1, 0), reported: .home)
        let rows = SBHSVNowLogic.games(source, round: 12)
        XCTAssertEqual(rows.count, 9)
        XCTAssertEqual(rows.first?.id, 1)
        XCTAssertEqual(rows.dropFirst().first?.id, 2)
        XCTAssertEqual(Set(rows.map(\.id)).count, 9)
    }
    func testWrongRoundNotSilentlySubstituted() {
        XCTAssertTrue(SBHSVNowLogic.games(data(future: true), round: 999).isEmpty)
    }
    func testEvaluationDoesNotMutateSnapshot() throws {
        let source = data(live: true, score: (1, 0), reported: .home)
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let before = try encoder.encode(source)
        _ = try evaluate(source)
        XCTAssertEqual(try encoder.encode(source), before)
    }
    func testPausePolicyRespectsAllFourGuards() {
        XCTAssertNil(SBHSVNowLogic.pauseReason(enabled: true, leagueEnabled: true, spoiler: false, online: true))
        XCTAssertNotNil(SBHSVNowLogic.pauseReason(enabled: false, leagueEnabled: true, spoiler: false, online: true))
        XCTAssertNotNil(SBHSVNowLogic.pauseReason(enabled: true, leagueEnabled: false, spoiler: false, online: true))
        XCTAssertNotNil(SBHSVNowLogic.pauseReason(enabled: true, leagueEnabled: true, spoiler: true, online: true))
        XCTAssertNotNil(SBHSVNowLogic.pauseReason(enabled: true, leagueEnabled: true, spoiler: false, online: false))
    }
    func testSharedTableOffersExplicitGoalDifferenceWithoutChangingDefaults() {
        XCTAssertEqual(StatBarTableLayout.fields(detailed: false), [.played, .goals, .points])
        XCTAssertEqual(StatBarTableLayout.fields(detailed: false, compactGoalDifference: true), [.played, .difference, .points])
        XCTAssertEqual(StatBarTableLayout.fields(detailed: true, compactGoalDifference: true), [.played, .wins, .draws, .losses, .goals, .points, .form])
    }
    func testGoalDifferenceDoesNotInventGoalTotals() {
        let row = StandingsRow(rank: "1", team: "Hamburger SV", played: "12", record: "–", goalDiff: "+7", points: "30", isMatchTeam: true)
        XCTAssertEqual(StatBarTableValues.value(.difference, row: row), "+7")
        XCTAssertEqual(StatBarTableValues.value(.goals, row: row), "–")
    }
}


final class SBHSVBuild9PresentationTests: XCTestCase {
    private func row(g16: Int = 6, g17: Int = 6, g18: Int = 8, best: Int = 10, worst: Int = 14) -> HSVProjection {
        HSVProjection(label: "Test", hsvPoints: 13, gap16: g16, gap17: g17, gap18: g18, bestRank: best, worstRank: worst)
    }
    func testSeasonUsesFourDigitYearsWithoutLocalizedGrouping() {
        XCTAssertEqual(SBHSVBuild9Presentation.season(2026), "2026/2027")
        XCTAssertFalse(SBHSVBuild9Presentation.season(2026).contains("."))
    }
    func testSeasonAcrossCenturyBoundary() {
        XCTAssertEqual(SBHSVBuild9Presentation.season(1999), "1999/2000")
    }
    func testRankOnlyAdvantageDoesNotClaimLargerGap16() {
        let best = row(), other = row(best: 11)
        let text = SBHSVBuild9Presentation.reason(current: best, variants: [best, other, other])
        XCTAssertEqual(text, "Günstigerer Punkterang · Abstand zu Platz 16–18 unverändert")
    }
    func testEquivalentVariantsAreExplicit() {
        let value = row()
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: value, variants: [value, value, value]), "Alle Ausgänge im Punkte-Modell gleichwertig")
    }
    func testPrimaryAdvantageIsNamed() {
        let best = row(g16: 7, g17: 7, g18: 9), other = row()
        XCTAssertTrue(SBHSVBuild9Presentation.reason(current: best, variants: [other, best]).contains("Größter Abstand zu Platz 16"))
    }
    func testPrimaryLossUsesExactPointDifference() {
        let current = row(), best = row(g16: 9, g17: 9, g18: 10)
        XCTAssertTrue(SBHSVBuild9Presentation.reason(current: current, variants: [current, best]).contains("3 Pkt. weniger"))
    }
    func testSecondary17LossDoesNotClaimPrimaryLoss() {
        let current = row(), best = row(g17: 7)
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: current, variants: [current, best]), "Abstand zu Platz 17 schlechter · Abstand zu Platz 16 gleich gut")
    }
    func testSecondary18LossDoesNotClaimPrimaryLoss() {
        let current = row(), best = row(g18: 9)
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: current, variants: [current, best]), "Abstand zu Platz 18 schlechter · Abstand zu Platz 16/17 gleich gut")
    }
    func testRankLossNamesTheActualCriterion() {
        let current = row(best: 11), best = row()
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: current, variants: [current, best]), "Punkterang schlechter · Abstand zu Platz 16–18 unverändert")
    }
    func testReasonIsIndependentOfVariantOrder() {
        let current = row(), other = row(best: 11)
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: current, variants: [other, current]), SBHSVBuild9Presentation.reason(current: current, variants: [current, other]))
    }
    func testGap17AdvantageNamesOnlyRelevantSecondaryCriterion() {
        let current = row(g17: 7), other = row()
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: current, variants: [current, other]), "Günstigerer Abstand zu Platz 17 · Abstand zu Platz 16 unverändert")
    }
    func testGap18AdvantageNamesOnlyRelevantSecondaryCriterion() {
        let current = row(g18: 9), other = row()
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: current, variants: [current, other]), "Günstigerer Abstand zu Platz 18 · Abstand zu Platz 16 unverändert")
    }
    func testEmptyVariantsNeverClaimAnAdvantage() {
        XCTAssertEqual(SBHSVBuild9Presentation.reason(current: row(), variants: []), "Keine Vergleichsvarianten verfügbar")
    }
}


final class SBHSVBuild10TransparencyTests: XCTestCase {
    private func screenSource() throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appendingPathComponent("Sources/StatBar/SBHSVCheckScreen.swift")
        return try String(contentsOf: file, encoding: .utf8)
    }
    func testForcedBuild9WindowAndOpaqueBackdropAreRemoved() throws {
        let source = try screenSource()
        XCTAssertFalse(source.contains("SBHSVBuild9WindowSurface"))
        XCTAssertFalse(source.contains("SBHSVBuild9OpaqueBackdrop"))
        XCTAssertFalse(source.contains("window.alphaValue ="))
        XCTAssertFalse(source.contains("window.isOpaque ="))
    }
    func testTransparencyEnvironmentIsNotOverriddenWithOne() throws {
        let source = try screenSource()
        XCTAssertFalse(source.contains(".environment(\\.sbPopupOpacity, 1)"))
    }
    func testExistingPreferenceAwareBackdropAndScreenStyleRemain() throws {
        let source = try screenSource()
        XCTAssertTrue(source.contains("SBWindowContrastBackdrop()"))
        XCTAssertTrue(source.contains(".matchdayScreen().hsvFanSpoilerShield()"))
        XCTAssertFalse(source.contains("windowBackgroundColor.withAlphaComponent(1)"))
    }
    func testBuild9SeasonAndPreciseReasonRemain() throws {
        let source = try screenSource()
        XCTAssertTrue(source.contains("Text(verbatim: SBHSVBuild9Presentation.season(data.season)"))
        XCTAssertTrue(source.contains("SBHSVUnifiedLiveLogic.evaluate(data, game: game, now: now, boundary: center.rank(data), goal: center.settings.goal(.men))"))
        XCTAssertTrue(source.contains("let evaluation: SBHSVUnifiedLiveEvaluation?"))
        XCTAssertTrue(source.contains("evaluation.reason(outcome)"))
        XCTAssertFalse(source.contains("SBHSVBuild9Presentation.reason(current: current, variants: evaluation.variants)"))
    }
    func testNoExtraVisualEffectOrBlurIsAddedToThisScreen() throws {
        let source = try screenSource()
        XCTAssertFalse(source.contains("NSVisualEffectView"))
        XCTAssertFalse(source.contains(".ultraThinMaterial"))
        XCTAssertFalse(source.contains(".blur("))
    }
}


final class SBWindowChrome14PolicyTests: XCTestCase {
    private func isolatedDefaults(_ body: (UserDefaults) -> Void) {
        let name = "StatBar.WindowChrome14.Tests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { XCTFail("Test defaults unavailable"); return }
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }
    func testMainWindowDefaultsToNormalDespiteLegacyPin() {
        isolatedDefaults { defaults in
            defaults.set(true, forKey: "StatBar.TablesStayInFront.v2")
            XCTAssertFalse(SBUnifiedWindowPinPolicy.isPinned(in: defaults))
        }
    }
    func testExplicitNewPinIsHonored() {
        isolatedDefaults { defaults in
            defaults.set(true, forKey: SBUnifiedWindowPinPolicy.key)
            XCTAssertTrue(SBUnifiedWindowPinPolicy.isPinned(in: defaults))
        }
    }
    func testExplicitNewPinCanBeDisabled() {
        isolatedDefaults { defaults in
            defaults.set(true, forKey: SBUnifiedWindowPinPolicy.key)
            defaults.set(false, forKey: SBUnifiedWindowPinPolicy.key)
            XCTAssertFalse(SBUnifiedWindowPinPolicy.isPinned(in: defaults))
        }
    }
    func testSolidWindowBackdropStaysOpaque() {
        let configuration = SBWindowAppearanceConfiguration(mode: .solid, transparency: 0.6)
        XCTAssertEqual(configuration.coverOpacity(reduced: false), 1)
    }
    func testTransparentWindowBackdropKeepsSelectedOpacity() {
        let configuration = SBWindowAppearanceConfiguration(mode: .transparent, transparency: 0.6)
        XCTAssertEqual(configuration.coverOpacity(reduced: false), 0.4, accuracy: 0.0001)
    }
    func testGlassWindowUsesSameSelectedCoverOpacity() {
        let configuration = SBWindowAppearanceConfiguration(mode: .glass, transparency: 0.6)
        XCTAssertEqual(configuration.coverOpacity(reduced: false), 0.4, accuracy: 0.0001)
    }
    func testAccessibilityStillOverridesTransparency() {
        let configuration = SBWindowAppearanceConfiguration(mode: .transparent, transparency: 0.6)
        XCTAssertEqual(configuration.coverOpacity(reduced: true), 1)
        XCTAssertEqual(configuration.coverOpacity(reduced: false, increasedContrast: true), 1)
    }
}


final class SBWindowChrome14NativeTests: XCTestCase {
    @MainActor
    func testTitlebarTransitionPreservesFrameAlphaAndOriginalStyleBits() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.alphaValue = 0.73
        let frame = window.frame
        let alpha = window.alphaValue
        let mask = window.styleMask
        SBWindowTitlebarApplier.apply(to: window)
        XCTAssertEqual(window.frame, frame)
        XCTAssertEqual(window.alphaValue, alpha)
        XCTAssertEqual(window.styleMask, mask.union(.fullSizeContentView))
        XCTAssertFalse(window.titlebarAppearsTransparent)
        SBWindowTitlebarApplier.apply(to: window)
        XCTAssertEqual(window.frame, frame)
        XCTAssertEqual(window.alphaValue, alpha)
        XCTAssertEqual(window.styleMask, mask.union(.fullSizeContentView))
    }
    @MainActor
    func testTitlebarPreparationDoesNotChangePanels() {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let frame = panel.frame
        let mask = panel.styleMask
        let alpha = panel.alphaValue
        let transparent = panel.titlebarAppearsTransparent
        SBWindowTitlebarApplier.apply(to: panel)
        XCTAssertEqual(panel.frame, frame)
        XCTAssertEqual(panel.styleMask, mask)
        XCTAssertEqual(panel.alphaValue, alpha)
        XCTAssertEqual(panel.titlebarAppearsTransparent, transparent)
    }
    @MainActor
    func testTitlebarPreparationDoesNotChangeBorderlessWindows() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let frame = window.frame
        let mask = window.styleMask
        let alpha = window.alphaValue
        let transparent = window.titlebarAppearsTransparent
        SBWindowTitlebarApplier.apply(to: window)
        XCTAssertEqual(window.frame, frame)
        XCTAssertEqual(window.styleMask, mask)
        XCTAssertEqual(window.alphaValue, alpha)
        XCTAssertEqual(window.titlebarAppearsTransparent, transparent)
    }
}


final class SBWindowChrome15ContrastTests: XCTestCase {
    @MainActor
    func testNativeTitlebarBackgroundIsNotSuppressed() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.titlebarAppearsTransparent = true
        SBWindowTitlebarApplier.apply(to: window)
        XCTAssertFalse(window.titlebarAppearsTransparent)
        SBWindowAppearanceApplier.apply(to: window, opaque: false)
        XCTAssertFalse(window.titlebarAppearsTransparent)
        XCTAssertFalse(window.isOpaque)
        XCTAssertEqual(window.backgroundColor, NSColor.clear)
    }
    @MainActor
    func testTrafficLightOpacityDoesNotAlterEnabledState() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        SBWindowTitlebarApplier.apply(to: window)
        let close = try XCTUnwrap(window.standardWindowButton(.closeButton))
        let minimize = try XCTUnwrap(window.standardWindowButton(.miniaturizeButton))
        let zoom = try XCTUnwrap(window.standardWindowButton(.zoomButton))
        close.alphaValue = 0.3; minimize.alphaValue = 0.3; zoom.alphaValue = 0.3
        close.isEnabled = false
        let enabled = [close.isEnabled, minimize.isEnabled, zoom.isEnabled]
        SBWindowTitlebarApplier.apply(to: window)
        XCTAssertEqual([close.alphaValue, minimize.alphaValue, zoom.alphaValue], [1, 1, 1])
        XCTAssertEqual([close.isEnabled, minimize.isEnabled, zoom.isEnabled], enabled)
    }
    @MainActor
    func testNativeChromeKeepsFrameWindowAlphaAndLevel() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.alphaValue = 0.73
        let frame = window.frame
        let level = window.level
        let alpha = window.alphaValue
        SBWindowTitlebarApplier.apply(to: window)
        SBWindowTitlebarApplier.apply(to: window)
        XCTAssertEqual(window.frame, frame)
        XCTAssertEqual(window.alphaValue, alpha)
        XCTAssertEqual(window.level, level)
        XCTAssertFalse(window.titlebarAppearsTransparent)
    }
}
