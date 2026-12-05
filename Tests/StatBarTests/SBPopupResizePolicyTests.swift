import Foundation
import XCTest
@testable import StatBar

final class SBPopupResizePolicyTests: XCTestCase {
    func h(available: CGFloat = 900, measured: CGFloat = 520, minimum: CGFloat = 360,
           saved: CGFloat? = nil, detail: Bool = false) -> CGFloat {
        SBPopupResizePolicy.height(available: available, measured: measured, minimum: minimum, saved: saved, detail: detail)
    }
    func testScreenIsNotCappedAtMeasuredContent() { XCTAssertEqual(SBPopupResizePolicy.screenMaximum(900),900);XCTAssertEqual(PopupVerticalSizing.contentMaximum(available:900,measured:520),520) }
    func testCanDragBeyondInitialHeight() { let start=CGRect(x:300,y:300,width:580,height:520);let result=PopupVerticalSizing.resizedFrame(start:start,downwardDelta:200,available:SBPopupResizePolicy.screenMaximum(900));XCTAssertEqual(result.height,720);XCTAssertEqual(result.maxY,start.maxY) }
    func testScreenStillLimitsDragging() { let start=CGRect(x:300,y:300,width:580,height:520);let result=PopupVerticalSizing.resizedFrame(start:start,downwardDelta:900,available:SBPopupResizePolicy.screenMaximum(780));XCTAssertEqual(result.height,780);XCTAssertEqual(result.width,580) }
    func testDetailAutomaticHeight() { XCTAssertEqual(h(detail:true),680) }
    func testDetailHeightDoesNotShrinkToShortCurrentDocument() { XCTAssertEqual(h(measured:120,detail:true),680) }
    func testDetailLongDocumentRemainsScrollable() { XCTAssertEqual(h(measured:1400,detail:true),680) }
    func testDetailClampsToSmallScreen() { XCTAssertEqual(h(available:600,detail:true),600) }
    func testDetailClampsBelowMinimumOnVerySmallScreen() { XCTAssertEqual(h(available:300,detail:true),300) }
    func testListDefaultUnchanged() { XCTAssertEqual(h(),520) }
    func testListAutomaticCapUnchanged() { XCTAssertEqual(h(measured:1400),520) }
    func testListShortDocumentMinimum() { XCTAssertEqual(h(measured:200),360) }
    func testChromeMinimumHonoured() { XCTAssertEqual(h(minimum:730,detail:true),730) }
    func testManualHeightAboveAutomaticCap() { XCTAssertEqual(h(saved:820,detail:true),820) }
    func testManualSmallerHeightNotOverwritten() { XCTAssertEqual(h(saved:520,detail:true),520) }
    func testManualHeightNotSnappedBackToContent() { XCTAssertEqual(h(measured:420,saved:780,detail:true),780) }
    func testManualScreenLimit() { XCTAssertEqual(h(available:760,saved:950,detail:true),760) }
    func testManualChromeFloor() { XCTAssertEqual(h(minimum:580,saved:520,detail:true),580) }
    func testInvalidManualFallsBackToAutomatic() { XCTAssertEqual(h(saved:CGFloat.nan,detail:true),680) }
    func testNegativeManualFallsBack() { XCTAssertEqual(h(saved:-10,detail:true),680) }
    func testInfiniteMeasuredFallsBack() { XCTAssertEqual(h(measured:.infinity,detail:true),680) }
    func testInvalidMinimumFallsBack() { XCTAssertEqual(h(minimum:.nan),520) }
    func testZeroSpace() { XCTAssertEqual(h(available:0,detail:true),0) }
    func testNegativeSpace() { XCTAssertEqual(SBPopupResizePolicy.screenMaximum(-10),0) }
    func testInvalidSpace() { XCTAssertEqual(h(available:.nan),0);XCTAssertEqual(h(available:.infinity),0) }
    func testTopAnchorOnLeftMonitor() { let start=CGRect(x:-1000,y:-250,width:580,height:520);let result=PopupVerticalSizing.resizedFrame(start:start,downwardDelta:240,available:900);XCTAssertEqual(result.minX,-1000);XCTAssertEqual(result.maxY,start.maxY);XCTAssertEqual(result.height,760) }
    func testGripRemainsOutsideContent() { XCTAssertEqual(PopupVerticalSizing.viewport(panelHeight:680),664) }
}
