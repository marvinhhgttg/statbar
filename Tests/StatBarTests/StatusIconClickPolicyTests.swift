import XCTest
import AppKit
@testable import StatBar

final class StatusIconClickPolicyTests: XCTestCase {
    func testRightClickOpensMenu() {
        XCTAssertTrue(StatusIconClickPolicy.opensContextMenu(type: .rightMouseUp, modifiers: []))
    }
    func testRightClickWithModifiersStillOpensMenu() {
        XCTAssertTrue(StatusIconClickPolicy.opensContextMenu(type: .rightMouseUp, modifiers: [.shift, .option]))
    }
    func testNormalLeftClickKeepsPopup() {
        XCTAssertFalse(StatusIconClickPolicy.opensContextMenu(type: .leftMouseUp, modifiers: []))
    }
    func testControlLeftClickOpensMenu() {
        XCTAssertTrue(StatusIconClickPolicy.opensContextMenu(type: .leftMouseUp, modifiers: .control))
    }
    func testCommandLeftClickDoesNotBecomeContextMenu() {
        XCTAssertFalse(StatusIconClickPolicy.opensContextMenu(type: .leftMouseUp, modifiers: .command))
    }
    func testMouseDownDoesNotTriggerASecondMenu() {
        XCTAssertFalse(StatusIconClickPolicy.opensContextMenu(type: .rightMouseDown, modifiers: []))
        XCTAssertFalse(StatusIconClickPolicy.opensContextMenu(type: .leftMouseDown, modifiers: .control))
    }
    func testOtherMouseButtonDoesNotBecomeContextMenu() {
        XCTAssertFalse(StatusIconClickPolicy.opensContextMenu(type: .otherMouseUp, modifiers: []))
    }
}
