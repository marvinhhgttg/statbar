import Foundation
import XCTest
@testable import StatBar

final class SBInterfaceTests: XCTestCase {
    func testMenuCommandsUnique() { XCTAssertEqual(Set(SBCommand.allCases.map(\.rawValue)).count, SBCommand.allCases.count) }
    func testMenuGroupsOrdered() { XCTAssertEqual(SBMenuGroup.allCases.map(\.rawValue), ["Übersicht", "Analysen", "Aktionen", "App"]) }
    func testEveryGroupContainsCommands() { for group in SBMenuGroup.allCases { XCTAssertTrue(SBCommand.allCases.contains { $0.group == group }) } }
    func testMailActionClearlyNamesDisplayedReport() { XCTAssertTrue(SBCommand.mail.title.contains("Angezeigten Bericht")) }
    func testMailActionIsNotARefreshOrAnalysis() { XCTAssertNotEqual(SBCommand.mail, .refresh); XCTAssertNotEqual(SBCommand.mail, .check) }
    func testAllCommandsHaveNamesAndSymbols() { for command in SBCommand.allCases { XCTAssertFalse(command.title.isEmpty); XCTAssertFalse(command.symbol.isEmpty) } }
    func testKeyFeaturesPresentInMenu() { for command in [SBCommand.home, .games, .tables, .check, .simulation, .mail, .refresh, .spoiler, .settings, .quit] { XCTAssertTrue(SBCommand.allCases.contains(command)) } }
    func testBodyAndNotesReadable() { XCTAssertGreaterThanOrEqual(SBTypography.body, 16); XCTAssertGreaterThanOrEqual(SBTypography.note, 14) }
    func testHeadingHierarchy() { XCTAssertGreaterThan(SBTypography.title, SBTypography.section); XCTAssertGreaterThan(SBTypography.section, SBTypography.body) }
    func testSpoilerBelongsToActions() { XCTAssertEqual(SBCommand.spoiler.group, .actions) }
}
