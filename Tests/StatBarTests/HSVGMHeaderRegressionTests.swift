import Foundation
import XCTest
@testable import StatBar

final class HSVGMHeaderRegressionTests: XCTestCase {
    func testCarriageReturnRejected() {
        XCTAssertThrowsError(try HSVGMEnvelope.header("Subject\rBcc: other@example.com"))
    }
    func testLineFeedRejected() {
        XCTAssertThrowsError(try HSVGMEnvelope.header("Subject\nBcc: other@example.com"))
    }
    func testCombinedCRLFRejected() {
        XCTAssertThrowsError(try HSVGMEnvelope.header("Subject\r\nBcc: other@example.com"))
    }
    func testUnicodeNewlineSeparatorsRejected() {
        for separator in ["\u{0085}", "\u{2028}", "\u{2029}"] {
            XCTAssertThrowsError(try HSVGMEnvelope.header("Subject" + separator + "Bcc: other@example.com"))
        }
    }
    func testControlCharactersRejected() {
        for control in ["\0", "\t", "\u{0001}", "\u{007f}"] {
            XCTAssertThrowsError(try HSVGMEnvelope.header("HSV" + control + "Report"))
        }
    }
    func testNormalUnicodeSubjectRoundTrips() throws {
        let subject = "HSV-Spieltagscheck · Grüße Δ16 · Spieltag 12"
        XCTAssertEqual(try decoded(HSVGMEnvelope.header(subject)), subject)
    }
    func testLongUnicodeSubjectRoundTripsAndKeepsWordLimit() throws {
        let subject = String(repeating: "HSV Grüße ⚽ Δ16 ", count: 25)
        let header = try HSVGMEnvelope.header(subject)
        XCTAssertEqual(try decoded(header), subject)
        XCTAssertTrue(header.components(separatedBy: "\r\n ").allSatisfy { $0.utf8.count <= 75 })
    }
    private func decoded(_ header: String) throws -> String {
        var result = ""
        for word in header.components(separatedBy: "\r\n ") {
            XCTAssertTrue(word.hasPrefix("=?UTF-8?B?")); XCTAssertTrue(word.hasSuffix("?="))
            let data = try XCTUnwrap(Data(base64Encoded: String(word.dropFirst(10).dropLast(2))))
            result += try XCTUnwrap(String(data: data, encoding: .utf8))
        }
        return result
    }
}
