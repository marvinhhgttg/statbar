import Foundation
import XCTest
@testable import StatBar

@MainActor
final class PopupBackgroundTests: XCTestCase {
    func testDefaultIsSolid() {
        let value = PopupBackgroundConfiguration()
        XCTAssertEqual(value.mode, .solid)
        XCTAssertFalse(value.usesMaterial(reduceTransparency: false))
        XCTAssertEqual(value.coverOpacity(reduceTransparency: false), 1)
    }
    func testGlassSliderEndpoints() {
        var value = PopupBackgroundConfiguration(mode: .glass, transparency: 0)
        XCTAssertFalse(value.usesMaterial(reduceTransparency: false))
        XCTAssertEqual(value.coverOpacity(reduceTransparency: false), 1)
        value.transparency = 1
        XCTAssertFalse(value.usesMaterial(reduceTransparency: false))
        XCTAssertEqual(value.coverOpacity(reduceTransparency: false), 0)
    }
    func testMidpointOnlyChangesBackgroundCover() {
        let value = PopupBackgroundConfiguration(mode: .glass, transparency: 0.37)
        XCTAssertEqual(value.coverOpacity(reduceTransparency: false), 0.63, accuracy: 0.00001)
    }
    func testAccessibilityForcesOpaque() {
        let value = PopupBackgroundConfiguration(mode: .glass, transparency: 1)
        XCTAssertFalse(value.usesMaterial(reduceTransparency: true))
        XCTAssertEqual(value.coverOpacity(reduceTransparency: true), 1)
        XCTAssertEqual(value.transparency, 1)
    }
    func testInvalidValuesAreClamped() {
        XCTAssertEqual(PopupBackgroundConfiguration(transparency: -5).fraction, 0)
        XCTAssertEqual(PopupBackgroundConfiguration(transparency: 5).fraction, 1)
        XCTAssertEqual(PopupBackgroundConfiguration(transparency: .nan).fraction, 0.5)
        XCTAssertEqual(PopupBackgroundConfiguration(transparency: .infinity).fraction, 0.5)
    }
    func testSettingsPersistIndependently() throws {
        let suite = "StatBar.PopupBackgroundTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = PopupBackgroundPreferences(defaults: defaults)
        prefs.update(notch: true, mode: .glass, transparency: 0.82)
        XCTAssertEqual(prefs.icon.mode, .solid)
        prefs.update(notch: false, mode: .glass, transparency: 0.24)
        let loaded = PopupBackgroundPreferences(defaults: defaults)
        XCTAssertEqual(loaded.notch.mode, .glass)
        XCTAssertEqual(loaded.notch.fraction, 0.82, accuracy: 0.00001)
        XCTAssertEqual(loaded.icon.fraction, 0.24, accuracy: 0.00001)
    }
    func testSolidModePreservesSlider() throws {
        let suite = "StatBar.PopupBackgroundTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = PopupBackgroundPreferences(defaults: defaults)
        prefs.update(notch: false, mode: .glass, transparency: 0.71)
        prefs.update(notch: false, mode: .solid)
        XCTAssertEqual(prefs.icon.fraction, 0.71, accuracy: 0.00001)
        XCTAssertEqual(prefs.icon.coverOpacity(reduceTransparency: false), 1)
    }
    func testCorruptPreferenceFallsBackToSolid() throws {
        let suite = "StatBar.PopupBackgroundTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("invalid".utf8), forKey: PopupBackgroundPreferences.storageKey(notch: true))
        XCTAssertEqual(PopupBackgroundPreferences(defaults: defaults).notch.mode, .solid)
    }
}
