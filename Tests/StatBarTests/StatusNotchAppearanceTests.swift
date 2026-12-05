import XCTest
@testable import StatBar

final class StatusNotchAppearanceTests: XCTestCase {
    func testIconModeHasGermanLabel() {
        XCTAssertEqual(DisplayMode.iconOnly.displayName, "Nur App-Symbol")
        XCTAssertEqual(DisplayMode.iconOnly.previewExample, "App-Symbol")
    }
    func testIconModeHasNoTextCandidates() {
        XCTAssertEqual(DisplayMode.iconOnly.menuBarCandidates(for: []), [""])
    }
    func testIconModeNeverUsesScoreDecorations() {
        XCTAssertFalse(DisplayMode.iconOnly.usesLogos)
        XCTAssertFalse(DisplayMode.iconOnly.showsContext)
        XCTAssertFalse(DisplayMode.iconOnly.showsTeams)
    }
    func testIconModeRoundTrip() throws {
        let data = try JSONEncoder().encode(DisplayMode.iconOnly)
        XCTAssertEqual(try JSONDecoder().decode(DisplayMode.self, from: data), .iconOnly)
    }
    func testLegacyDisplayModeStillDecodes() throws {
        let data = Data("\"logoDetailed\"".utf8)
        XCTAssertEqual(try JSONDecoder().decode(DisplayMode.self, from: data), .logoDetailed)
    }
    func testInitialWidthExpandsNarrowPanels() {
        XCTAssertEqual(StatusNotchAppearancePolicy.initialWidth(existing: 106), 150)
        XCTAssertEqual(StatusNotchAppearancePolicy.initialWidth(existing: 140), 150)
    }
    func testInitialWidthPreservesAlreadyWidePanels() {
        XCTAssertEqual(StatusNotchAppearancePolicy.initialWidth(existing: 170), 170)
    }
    func testInitialWidthClampsInvalidValues() {
        XCTAssertEqual(StatusNotchAppearancePolicy.initialWidth(existing: 300), 180)
        XCTAssertEqual(StatusNotchAppearancePolicy.initialWidth(existing: .nan), 150)
        XCTAssertEqual(StatusNotchAppearancePolicy.initialWidth(existing: .infinity), 150)
    }
}
