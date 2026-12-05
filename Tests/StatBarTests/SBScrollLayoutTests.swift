import Foundation
import AppKit
import SwiftUI
import XCTest
@testable import StatBar

final class SBScrollLayoutTests: XCTestCase, @unchecked Sendable {
    func testViewportHonorsWidth() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:380,height:160).width,380) }
    func testViewportHonorsHeight() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:380,height:160).height,160) }
    func testZeroProposalCanShrink() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:0,height:0),.zero) }
    func testNegativeProposalClamped() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:-1,height:-1),.zero) }
    func testUnspecifiedHasFiniteIdeal() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:nil,height:nil),CGSize(width:320,height:240)) }
    func testInfiniteWidthNotLeaked() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:CGFloat.infinity,height:120).width,320) }
    func testInfiniteHeightNotLeaked() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:380,height:CGFloat.infinity).height,240) }
    func testNanProposalNotLeaked() throws { XCTAssertEqual(SBScrollViewportGeometry.viewport(width:CGFloat.nan,height:CGFloat.nan),CGSize(width:320,height:240)) }
    func testDocumentNotLimitedByViewport() throws { XCTAssertEqual(SBScrollViewportGeometry.document(width:380,height:710),CGSize(width:380,height:710));XCTAssertEqual(SBScrollViewportGeometry.viewport(width:380,height:120).height,120) }
    func testDocumentKeepsFractionalWidth() throws { XCTAssertEqual(SBScrollViewportGeometry.document(width:379.5,height:710)?.width,379.5) }
    func testDocumentHeightRoundedUp() throws { XCTAssertEqual(SBScrollViewportGeometry.document(width:380,height:310.1)?.height,311) }
    func testEmptyDocumentHasStableFrame() throws { XCTAssertEqual(SBScrollViewportGeometry.document(width:380,height:0)?.height,1) }
    func testZeroWidthDeferred() throws { XCTAssertNil(SBScrollViewportGeometry.document(width:0,height:200)) }
    func testPlaceholderWidthDeferred() throws { XCTAssertNil(SBScrollViewportGeometry.document(width:1,height:200)) }
    func testInvalidDocumentWidthRejected() throws { XCTAssertNil(SBScrollViewportGeometry.document(width:.nan,height:200)) }
    func testInvalidDocumentHeightRejected() throws { XCTAssertNil(SBScrollViewportGeometry.document(width:380,height:.infinity));XCTAssertNil(SBScrollViewportGeometry.document(width:380,height:-1)) }
    func testScrollTopReachable() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(0,document:710,viewport:120),0) }
    func testScrollOffsetPreserved() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(200,document:710,viewport:120),200) }
    func testScrollBottomClamped() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(1000,document:710,viewport:120),590) }
    func testNegativeOffsetCannotHideTop() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(-50,document:710,viewport:120),0) }
    func testShortDocumentStartsAtTop() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(200,document:80,viewport:300),0) }
    func testResizeToLargerViewportClampsOffset() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(500,document:710,viewport:500),210) }
    func testInvalidOffsetSafe() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(.nan,document:710,viewport:120),0) }
    func testInvalidDocumentOffsetSafe() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(200,document:.infinity,viewport:120),0) }
    func testInvalidViewportOffsetSafe() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(200,document:710,viewport:.nan),0) }
    func testIconAndNotchSeparate() throws { XCTAssertNotEqual(SBScrollViewportGeometry.context(compact:true,notch:false),SBScrollViewportGeometry.context(compact:true,notch:true)) }
    func testPopupAndWindowSeparate() throws { XCTAssertNotEqual(SBScrollViewportGeometry.context(compact:true,notch:false),SBScrollViewportGeometry.context(compact:false,notch:false)) }
    func testWindowIgnoresLastNotchFlag() throws { XCTAssertEqual(SBScrollViewportGeometry.context(compact:false,notch:false),SBScrollViewportGeometry.context(compact:false,notch:true)) }
    func testScrollingNeedsDocumentNotViewportHeight() throws { let d=try XCTUnwrap(SBScrollViewportGeometry.document(width:380,height:400));let v=SBScrollViewportGeometry.viewport(width:380,height:100);XCTAssertEqual(SBScrollViewportGeometry.offset(300,document:d.height,viewport:v.height),300) }
    func testZeroHeightViewportIsFinite() throws { XCTAssertEqual(SBScrollViewportGeometry.offset(5,document:100,viewport:0),5) }
    func testNativeHostingUsesNarrowVerticalFallback() async {
        await MainActor.run {
            _ = NSApplication.shared
            let host = NSHostingView(rootView: SBWidthBoundScrollDocument(content: SBScrollRegressionSample(), width: 200, onLayout: {}))
            host.sizingOptions = [.intrinsicContentSize]
            host.setFrameSize(NSSize(width:200,height:1));host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize.width,200,accuracy:2)
            XCTAssertGreaterThanOrEqual(host.fittingSize.height,129)
        }
    }
    func testNativeHostingUsesWideHorizontalFallback() async {
        await MainActor.run {
            _ = NSApplication.shared
            let host = NSHostingView(rootView: SBWidthBoundScrollDocument(content: SBScrollRegressionSample(), width: 400, onLayout: {}))
            host.sizingOptions = [.intrinsicContentSize]
            host.setFrameSize(NSSize(width:400,height:1));host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize.height,90,accuracy:2)
        }
    }
    func testNativeHostingReflowsWhenWidthChanges() async {
        await MainActor.run {
            _ = NSApplication.shared
            let host = NSHostingView(rootView: SBWidthBoundScrollDocument(content: SBScrollRegressionSample(), width: 400, onLayout: {}))
            host.sizingOptions = [.intrinsicContentSize]
            host.setFrameSize(NSSize(width:400,height:1));host.layoutSubtreeIfNeeded()
            let wide = host.fittingSize.height
            host.rootView = SBWidthBoundScrollDocument(content: SBScrollRegressionSample(), width: 200, onLayout: {})
            host.setFrameSize(NSSize(width:200,height:max(1,wide)));host.layoutSubtreeIfNeeded()
            XCTAssertGreaterThanOrEqual(host.fittingSize.height,wide+39)
        }
    }
}
@MainActor
private struct SBScrollRegressionSample: View {
    var body: some View {
        VStack(spacing:0) {
            Color.clear.frame(height:30)
            ViewThatFits(in:.horizontal) {
                HStack(spacing:0) { Color.clear.frame(width:160,height:40);Color.clear.frame(width:160,height:40) }
                VStack(spacing:0) { Color.clear.frame(width:160,height:40);Color.clear.frame(width:160,height:40) }
            }
            Color.clear.frame(height:20)
        }
    }
}
