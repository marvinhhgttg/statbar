import AppKit
import XCTest
@testable import StatBar

final class SBWindowAppearanceTests: XCTestCase, @unchecked Sendable {
    func testThreeModes() { XCTAssertEqual(SBWindowAppearanceMode.allCases.count, 3) }
    func testDefaultGlass() { XCTAssertEqual(SBWindowAppearanceConfiguration().mode, .glass) }
    func testDefault45Percent() { XCTAssertEqual(SBWindowAppearanceConfiguration().fraction, 0.45) }
    func testLowerClamp() { XCTAssertEqual(SBWindowAppearanceConfiguration(transparency: -1).fraction, 0) }
    func testUpperClamp() { XCTAssertEqual(SBWindowAppearanceConfiguration(transparency: 2).fraction, 0.8) }
    func testNaNFallback() { XCTAssertEqual(SBWindowAppearanceConfiguration(transparency: .nan).fraction, 0.45) }
    func testInfinityFallback() { XCTAssertEqual(SBWindowAppearanceConfiguration(transparency: .infinity).fraction, 0.45) }
    func testSolidAlwaysCovers() { XCTAssertEqual(SBWindowAppearanceConfiguration(mode: .solid, transparency: 0.8).coverOpacity(reduced: false), 1) }
    func testGlassCover() { XCTAssertEqual(SBWindowAppearanceConfiguration().coverOpacity(reduced: false), 0.55, accuracy: 0.001) }
    func testReducedTransparencyWins() { XCTAssertEqual(SBWindowAppearanceConfiguration(mode: .transparent).effectiveMode(reduced: true), .solid) }
    func testIncreasedContrastWins() { XCTAssertEqual(SBWindowAppearanceConfiguration().effectiveMode(reduced: false, increasedContrast: true), .solid) }
    func testZeroActsOpaque() { XCTAssertEqual(SBWindowAppearanceConfiguration(mode: .transparent, transparency: 0).effectiveMode(reduced: false), .solid) }
    func testGlassCardsAreTranslucentButSeparate() { let opacity = SBWindowAppearanceConfiguration().cardOpacity(reduced: false); XCTAssertGreaterThan(opacity, 0); XCTAssertLessThan(opacity, 1) }
    func testTransparentCardsHaveNoExtraFill() { XCTAssertEqual(SBWindowAppearanceConfiguration(mode: .transparent).cardOpacity(reduced: false), 0) }
    func testReducedCardsOpaque() { XCTAssertEqual(SBWindowAppearanceConfiguration().cardOpacity(reduced: true), 1) }
    func testSeparateMacKey() { XCTAssertTrue(SBWindowAppearancePolicy.key.contains(".Mac.")); XCTAssertFalse(SBWindowAppearancePolicy.key.contains("PopupBackground")) }
    func testConfigurationRoundTrip() throws {
        let value = SBWindowAppearanceConfiguration(mode: .transparent, transparency: 0.63)
        XCTAssertEqual(try JSONDecoder().decode(SBWindowAppearanceConfiguration.self, from: JSONEncoder().encode(value)), value)
    }
    func testPreferencesPersistWithoutTouchingOtherDefaults() async {
        await MainActor.run {
            let suite = "StatBar.WindowAppearanceTests." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set("unchanged", forKey: "StatBar.PopupBackground.icon.v1")
            let prefs = SBWindowAppearancePreferences(defaults: defaults)
            prefs.update(mode: .transparent, transparency: 0.7)
            let reloaded = SBWindowAppearancePreferences(defaults: defaults)
            XCTAssertEqual(reloaded.value.mode, .transparent); XCTAssertEqual(reloaded.value.fraction, 0.7)
            XCTAssertEqual(defaults.string(forKey: "StatBar.PopupBackground.icon.v1"), "unchanged")
        }
    }
    func testNativeWindowAlphaAndGeometryStayUnchanged() async {
        await MainActor.run {
            _ = NSApplication.shared
            let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 300), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.alphaValue = 0.73; window.level = .floating
            let frame = window.frame, mask = window.styleMask
            SBWindowAppearanceApplier.apply(to: window, opaque: false)
            XCTAssertFalse(window.isOpaque); XCTAssertEqual(window.backgroundColor.alphaComponent, 0)
            XCTAssertEqual(window.alphaValue, 0.73, accuracy: 0.001)
            XCTAssertEqual(window.frame, frame); XCTAssertEqual(window.styleMask, mask); XCTAssertEqual(window.level, .floating)
            SBWindowAppearanceApplier.apply(to: window, opaque: true)
            XCTAssertTrue(window.isOpaque); XCTAssertEqual(window.backgroundColor.alphaComponent, 1)
        }
    }
    func testPanelsRemainUntouched() async {
        await MainActor.run {
            _ = NSApplication.shared
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 150), styleMask: [.titled], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            defer { panel.close() }
            panel.isOpaque = true; panel.backgroundColor = .red
            SBWindowAppearanceApplier.apply(to: panel, opaque: false)
            XCTAssertTrue(panel.isOpaque); XCTAssertEqual(panel.backgroundColor, NSColor.red)
        }
    }
    func testMaterialDoesNotInterceptClicks() async {
        await MainActor.run {
            _ = NSApplication.shared
            let effect = SBWindowMaterialEffect(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
            XCTAssertNil(effect.hitTest(NSPoint(x: 100, y: 100)))
        }
    }
}


// StatBar window appearance v2 regressions.
final class SBWindowAppearanceV2Tests: XCTestCase, @unchecked Sendable {
    func testTransparentNeverStacksAdditionalCardFill() {
        for percent in 1...80 {
            let value = SBWindowAppearanceConfiguration(mode: .transparent, transparency: Double(percent) / 100)
            XCTAssertEqual(value.cardOpacity(reduced: false), 0)
        }
    }
    func testTransparentSidebarHasNoAdditionalFill() {
        XCTAssertEqual(SBWindowAppearanceConfiguration(mode: .transparent).sidebarCoverOpacity(reduced: false), 0)
    }
    func testGlassHasLighterCardFill() {
        XCTAssertEqual(SBWindowAppearanceConfiguration(mode: .glass).cardOpacity(reduced: false), 0.32, accuracy: 0.001)
    }
    func testGlassSidebarRemainsSeparated() {
        let value = SBWindowAppearanceConfiguration(mode: .glass)
        XCTAssertGreaterThan(value.sidebarCoverOpacity(reduced: false), value.coverOpacity(reduced: false))
    }
    func testReduceTransparencyMakesEverySurfaceOpaque() {
        for mode in SBWindowAppearanceMode.allCases {
            let value = SBWindowAppearanceConfiguration(mode: mode)
            XCTAssertEqual(value.coverOpacity(reduced: true), 1)
            XCTAssertEqual(value.cardOpacity(reduced: true), 1)
            XCTAssertEqual(value.sidebarCoverOpacity(reduced: true), 1)
        }
    }
    func testIncreasedContrastMakesEverySurfaceOpaque() {
        let value = SBWindowAppearanceConfiguration(mode: .transparent)
        XCTAssertEqual(value.cardOpacity(reduced: false, increasedContrast: true), 1)
        XCTAssertEqual(value.sidebarCoverOpacity(reduced: false, increasedContrast: true), 1)
    }
    func testZeroTransparencyAndSolidStayOpaque() {
        for value in [SBWindowAppearanceConfiguration(mode: .transparent, transparency: 0), SBWindowAppearanceConfiguration(mode: .solid)] {
            XCTAssertEqual(value.cardOpacity(reduced: false), 1)
            XCTAssertEqual(value.sidebarCoverOpacity(reduced: false), 1)
        }
    }
}
