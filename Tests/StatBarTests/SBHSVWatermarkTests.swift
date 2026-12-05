import XCTest
import AppKit
@testable import StatBar

final class SBHSVWatermarkTests: XCTestCase, @unchecked Sendable {
    func testDefaultEightPercent() { XCTAssertEqual(SBHSVWatermarkPolicy.initialStrength,0.08) }
    func testLowerBound() { XCTAssertEqual(SBHSVWatermarkPolicy.strength(-1),0.02) }
    func testUpperBound() { XCTAssertEqual(SBHSVWatermarkPolicy.strength(3),0.20) }
    func testNaNFallback() { XCTAssertEqual(SBHSVWatermarkPolicy.strength(.nan),0.08) }
    func testInfinityFallback() { XCTAssertEqual(SBHSVWatermarkPolicy.strength(.infinity),0.08) }
    func testEnabled() { XCTAssertEqual(SBHSVWatermarkPolicy.opacity(0.08,enabled:true,reduced:false,contrast:false),0.08) }
    func testDisabled() { XCTAssertEqual(SBHSVWatermarkPolicy.opacity(0.08,enabled:false,reduced:false,contrast:false),0) }
    func testReducedTransparency() { XCTAssertEqual(SBHSVWatermarkPolicy.opacity(0.08,enabled:true,reduced:true,contrast:false),0) }
    func testContrast() { XCTAssertEqual(SBHSVWatermarkPolicy.opacity(0.08,enabled:true,reduced:false,contrast:true),0.04) }
    func testReducedWinsOverContrast() { XCTAssertEqual(SBHSVWatermarkPolicy.opacity(0.2,enabled:true,reduced:true,contrast:true),0) }
    func testKeysAreMacSpecific() { XCTAssertTrue(SBHSVWatermarkPolicy.enabledKey.contains(".Mac."));XCTAssertTrue(SBHSVWatermarkPolicy.strengthKey.contains(".Mac.")) }
    func testSliderRange() { for i in 2...20 { XCTAssertEqual(SBHSVWatermarkPolicy.strength(Double(i)/100),Double(i)/100) } }
    func testEmbeddedPNGDecodesWithTransparentOutside() async throws {
        try await MainActor.run {
            let data = try XCTUnwrap(SBHSVWatermarkImage.data)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data:data))
            XCTAssertEqual(bitmap.pixelsWide,1024);XCTAssertEqual(bitmap.pixelsHigh,1024)
            XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x:0,y:0)).alphaComponent,0,accuracy:0.001)
            XCTAssertNotNil(SBHSVWatermarkImage.image)
        }
    }
}
