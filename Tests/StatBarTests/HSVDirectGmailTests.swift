import Foundation
import XCTest
@testable import StatBar

final class HSVDirectGmailTests: XCTestCase {
    func testPKCERFC7636() {
        XCTAssertEqual(HSVGMOAuth.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }
    func testRandomStateEntropyAndEncoding() throws {
        let a = try HSVGMOAuth.random(), b = try HSVGMOAuth.random()
        XCTAssertEqual(a.count, 43); XCTAssertNotEqual(a, b)
        XCTAssertFalse(a.contains("=")); XCTAssertFalse(a.contains("+")); XCTAssertFalse(a.contains("/"))
    }
    func testDesktopClientAcceptedWithoutTrustingEndpoints() throws {
        let data = Data(#"{"installed":{"client_id":"example.apps.googleusercontent.com","client_secret":"local","token_uri":"https://evil.invalid/token"}}"#.utf8)
        let config = try HSVGMConfig.parse(data)
        XCTAssertEqual(config.clientID, "example.apps.googleusercontent.com")
        XCTAssertEqual(config.clientSecret, "local")
    }
    func testWebClientAndServiceAccountRejected() {
        XCTAssertThrowsError(try HSVGMConfig.parse(Data(#"{"web":{"client_id":"example.apps.googleusercontent.com"}}"#.utf8)))
        XCTAssertThrowsError(try HSVGMConfig.parse(Data(#"{"type":"service_account"}"#.utf8)))
    }
    func testOversizedConfigRejected() { XCTAssertThrowsError(try HSVGMConfig.parse(Data(repeating: 32, count: 65537))) }
    func testStateAndPathRequired() throws {
        XCTAssertEqual(try HSVGMOAuth.callback("/callback?state=secret&code=abc", path: "/callback", state: "secret"), "abc")
        XCTAssertNil(try HSVGMOAuth.callback("/callback?state=wrong&code=abc", path: "/callback", state: "secret"))
        XCTAssertNil(try HSVGMOAuth.callback("/other?state=secret&code=abc", path: "/callback", state: "secret"))
    }
    func testDuplicateStateOrCodeRejected() throws {
        XCTAssertNil(try HSVGMOAuth.callback("/callback?state=s&state=s&code=abc", path: "/callback", state: "s"))
        XCTAssertNil(try HSVGMOAuth.callback("/callback?state=s&code=a&code=b", path: "/callback", state: "s"))
    }
    func testDeniedConsentIsNotSuccess() {
        XCTAssertThrowsError(try HSVGMOAuth.callback("/callback?state=s&error=access_denied", path: "/callback", state: "s"))
    }
    func testMissingCodeIsNotSuccess() throws {
        XCTAssertNil(try HSVGMOAuth.callback("/callback?state=s", path: "/callback", state: "s"))
    }
    func testFormEncodingEscapesSeparators() {
        let data = HSVGMOAuth.form(["code": "a+b&c=d"])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "code=a%2Bb%26c%3Dd")
    }
    func testHTMLInjectionEscaped() {
        XCTAssertEqual(HSVGMEnvelope.escape("<script>&\"'"), "&lt;script&gt;&amp;&quot;&#39;")
    }
    func testMailHeaderInjectionRejected() {
        XCTAssertThrowsError(try HSVGMEnvelope.header("Subject\r\nBcc: other@example.com"))
    }
    func testUTF8SubjectFoldedIntoSafeWords() throws {
        let value = try HSVGMEnvelope.header(String(repeating: "Grüße Δ16 ", count: 20))
        XCTAssertTrue(value.components(separatedBy: "\r\n ").allSatisfy { $0.utf8.count <= 75 })
    }
    private func report() -> HSVAnalysisReport {
        let date = Date(timeIntervalSince1970: 1800000000)
        let team = HSVTableTeam(name: "Hamburger SV", points: 13, played: 11, goalDifference: -3, rank: 14)
        let input = HSVAnalysisInput(assembledAt: date, season: 2026, table: [team], round: 12, fixtures: [], ownGame: nil, nextGame: nil, hsvForm: ["Sieg"], opponentForm: [], hasWeekendGames: true, stale: true, lastScoreNetwork: date, lastTableNetwork: date)
        let baseline = HSVProjection(label: "Basis", hsvPoints: 13, gap16: 6, gap17: 7, gap18: 8, bestRank: 14, worstRank: 14)
        return HSVAnalysisReport(id: "snapshot-test", createdAt: date, phase: "Vorschau", input: input, baseline: baseline, scenarios: [], wishes: [], narrative: "Text <script>bad()</script>", engine: "Regelbasierte Auswertung", note: "Hinweis")
    }
    func testSnapshotHasRecipientDataAndWarnings() throws {
        let value = try HSVGMEnvelope.make(report())
        XCTAssertEqual(value.recipient, "marc.reichpietsch@gmail.com")
        XCTAssertTrue(value.plain.contains("13 |" ) || value.plain.contains("| 13"))
        XCTAssertTrue(value.plain.contains("ACHTUNG")); XCTAssertTrue(String(decoding: value.reportJSON, as: UTF8.self).contains("snapshot-test"))
        XCTAssertTrue(value.html.contains("&lt;script&gt;")); XCTAssertFalse(value.html.contains("<script>bad()"))
        XCTAssertTrue(value.html.contains("#e8f3ff"))
    }
    func testSameStoredReportSameFingerprint() throws {
        let a = try HSVGMEnvelope.make(report()), b = try HSVGMEnvelope.make(report())
        XCTAssertEqual(a.fingerprint, b.fingerprint)
    }
    func testMIMEHasTextAndHTMLWithoutExtraRecipients() throws {
        let message = String(decoding: try HSVGMEnvelope.make(report()).mime(), as: UTF8.self)
        XCTAssertTrue(message.contains("To: marc.reichpietsch@gmail.com\r\n"))
        XCTAssertTrue(message.contains("multipart/alternative")); XCTAssertTrue(message.contains("multipart/mixed"))
        XCTAssertTrue(message.contains("filename=\"HSV-Spieltagscheck.json\""))
        XCTAssertTrue(message.contains("text/plain; charset=utf-8")); XCTAssertTrue(message.contains("text/html; charset=utf-8"))
        XCTAssertFalse(message.contains("\r\nCc:")); XCTAssertFalse(message.contains("\r\nBcc:"))
    }
    func testOnlySendScopeDeclared() {
        XCTAssertEqual(HSVGMOAuth.scope, "https://www.googleapis.com/auth/gmail.send")
    }
}
