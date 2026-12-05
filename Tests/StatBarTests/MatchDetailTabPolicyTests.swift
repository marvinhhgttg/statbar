import XCTest
@testable import StatBar

final class MatchDetailTabPolicyTests: XCTestCase {
    private func choose(_ available: [String], current: String = "Tore", userSelected: Bool = false) -> String? {
        MatchDetailTabPolicy.preferred(available: available, current: current, table: "Tabelle / Form", userSelected: userSelected)
    }
    func testTableIsPreferredOverGoals() { XCTAssertEqual(choose(["Tore", "Tabelle / Form", "Info"]), "Tabelle / Form") }
    func testNoDataDoesNotInventTab() { XCTAssertNil(choose([])) }
    func testFirstAvailableFallback() { XCTAssertEqual(choose(["Tore", "Info"]), "Tore") }
    func testDeliberateSelectionIsPreserved() { XCTAssertEqual(choose(["Tore", "Tabelle / Form", "Info"], current: "Info", userSelected: true), "Info") }
    func testMissingDeliberateSelectionFallsBackToTable() { XCTAssertEqual(choose(["Tore", "Tabelle / Form"], current: "Info", userSelected: true), "Tabelle / Form") }
    func testLateTableWinsOverAutomaticFallback() { XCTAssertEqual(choose(["Tore", "Tabelle / Form"], current: "Tore"), "Tabelle / Form") }
    func testLateTableDoesNotOverrideUserGoalsChoice() { XCTAssertEqual(choose(["Tore", "Tabelle / Form"], current: "Tore", userSelected: true), "Tore") }
}
