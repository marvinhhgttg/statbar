import Foundation
import CryptoKit

struct HSVGMEnvelope: Identifiable {
    let id = UUID()
    let recipient: String
    let subject: String
    let plain: String
    let html: String
    let fingerprint: String
    let reportJSON: Data
    static func make(_ report: HSVAnalysisReport) throws -> HSVGMEnvelope {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        let snapshot = try encoder.encode(report)
        let round = report.input.round.map { "Spieltag \($0)" } ?? "Spieltag offen"
        let subject = "HSV-Spieltagscheck · \(round) · \(report.createdAt.formatted(date: .abbreviated, time: .shortened))"
        let hsv = report.input.table.first { OpenLigaIdentity.same($0.name, "Hamburger SV") }
        let summary = hsv.map { "HSV auf Platz \($0.rank) mit \($0.points) Punkten aus \($0.played) Spielen. Δ16: \(report.baseline.gap16)." } ?? "HSV-Zuordnung in der gespeicherten Tabelle fehlt."
        var lines = [subject, report.phase + " · " + report.engine, "Bericht erstellt: " + stamp(report.createdAt),
            "Daten zusammengestellt: " + stamp(report.input.assembledAt), "", "KURZFASSUNG", summary]
        var warnings = ["Gespeicherter Bericht, keine neue Abfrage beim Versand. Gemeldete Stände sind kein bestätigter Live-Status.",
            "Einzelne Ergebniswünsche sind kein gemeinsam optimiertes Ergebnispaket. Punkteränge sind Spannen, keine exakten Platzierungsprognosen."]
        if report.input.stale { warnings.append("ACHTUNG: Die Berichtsdaten waren als veraltet/gespeichert gekennzeichnet.") }
        if let note = report.note { warnings.append(note) }
        if report.input.tableMatchesCompletedResults == false { warnings.append("Quelltabelle und abgeschlossene Ergebnisse sind nicht als übereinstimmend bestätigt.") }
        lines += ["", "HINWEISE"] + warnings + ["", "AUSWERTUNG", report.narrative, "", "QUELLTABELLE", "Platz | Verein | Spiele | TD | Punkte"]
        let tableRows = report.input.table.sorted { $0.rank < $1.rank }
        lines += tableRows.map { "\($0.rank) | \($0.name) | \($0.played) | \($0.goalDifference) | \($0.points)" }
        lines += ["", "AUSGANGSLAGE"] + projectionLines([report.baseline])
        if let own = report.input.ownGame { lines += ["HSV-Partie: \(own.home) – \(own.away). \(own.state(now: report.input.assembledAt))"] }
        if let next = report.input.nextGame { lines += ["Nächste HSV-Partie: \(next.home) – \(next.away). \(next.state(now: report.input.assembledAt))"] }
        lines += ["", "HSV-SZENARIEN"] + projectionLines(report.scenarios)
        for wish in report.wishes {
            lines += ["", "\(wish.fixture.home) – \(wish.fixture.away)", wish.recommendation, HSVRestMath.wishReason(wish)] + projectionLines(wish.variants)
        }
        lines += ["", "FORM UND SPIELTAGSBESTAND"] + report.input.hsvForm + report.input.opponentForm
        for game in report.input.fixtures { lines += ["\(game.home) – \(game.away): \(game.state(now: report.input.assembledAt))", "Quellenmeldung: \(game.sourceUpdate ?? "nicht erfasst")"] }
        lines += ["", "ZUSATZBERECHNUNGEN"] + supplementLines(report.supplement)
        lines += ["", "Letzter Spiel-Datenabruf: " + stamp(report.input.lastScoreNetwork), "Letzter Tabellenabruf: " + stamp(report.input.lastTableNetwork),
            "Daten: OpenLigaDB · ODbL · https://www.openligadb.de/lizenz", "", "Der vollständige strukturierte Bericht liegt zusätzlich als HSV-Spieltagscheck.json bei."]
        let plain = lines.joined(separator: "\n")
        var html = "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"></head><body style=\"font-family:Arial,sans-serif;font-size:16px;line-height:1.55;color:#17202a;background:#fff;margin:0;padding:24px\"><div style=\"max-width:1100px;margin:auto\">"
        html += "<h1>" + escape(subject) + "</h1><p>" + escape(report.phase + " · " + report.engine) + "</p>"
        html += "<div style=\"padding:18px;background:#e8f3ff;border:1px solid #b7d8f8;border-radius:10px\"><h2 style=\"margin-top:0\">Kurzfassung</h2><p>" + escape(summary) + "</p><p>Bericht: " + escape(stamp(report.createdAt)) + "<br>Daten: " + escape(stamp(report.input.assembledAt)) + "</p></div>"
        html += "<h2>Datenstand und Hinweise</h2><ul>" + warnings.map { "<li>" + escape($0) + "</li>" }.joined() + "</ul>"
        html += "<h2>Einordnung</h2><p>" + escape(report.narrative).replacingOccurrences(of: "\n", with: "<br>") + "</p>"
        html += "<h2>Gespeicherte Quelltabelle</h2>" + table(headers: ["Platz", "Verein", "Spiele", "TD", "Punkte"], rows: tableRows.map { [String($0.rank), $0.name, String($0.played), String($0.goalDifference), String($0.points)] })
        html += "<h2>Ausgangslage</h2>" + projectionHTML([report.baseline]) + "<h2>HSV-Szenarien</h2>" + projectionHTML(report.scenarios)
        if let own = report.input.ownGame { html += "<p>HSV-Partie: " + escape(own.home + " – " + own.away + ". " + own.state(now: report.input.assembledAt)) + "</p>" }
        if let next = report.input.nextGame { html += "<p>Nächste HSV-Partie: " + escape(next.home + " – " + next.away + ". " + next.state(now: report.input.assembledAt)) + "</p>" }
        html += "<h2>Konkurrenz – isolierte Einzelbetrachtungen</h2>"
        for wish in report.wishes {
            html += "<h3>" + escape(wish.fixture.home + " – " + wish.fixture.away) + "</h3><p>" + escape(wish.recommendation) + "<br>" + escape(HSVRestMath.wishReason(wish)) + "</p>" + projectionHTML(wish.variants)
        }
        html += "<h2>Form, Spieltagsbestand und Zusatzberechnungen</h2><p>Der folgende Text enthält den gesamten gespeicherten Bericht einschließlich aller Zusatzberechnungen und Quelldaten, ohne erneuten Abruf. Der vollständige strukturierte Bericht liegt zusätzlich als JSON-Datei bei.</p><pre style=\"white-space:pre-wrap;overflow-wrap:anywhere;font-size:14px\">" + escape(lines.suffix(from: lines.firstIndex(of: "FORM UND SPIELTAGSBESTAND") ?? 0).joined(separator: "\n")) + "</pre></div></body></html>"
        return HSVGMEnvelope(recipient: HSVGMOAuth.recipient, subject: subject, plain: plain, html: html,
            fingerprint: HSVGMOAuth.b64url(Data(SHA256.hash(data: snapshot))), reportJSON: snapshot)
    }
    private static func supplementLines(_ value: HSVSupplement?) -> [String] {
        guard let value else { return ["Keine gespeicherten Zusatzberechnungen vorhanden."] }
        var lines = [value.note, "Noch offene Partien: \(value.remainingCount); davon heute: \(value.todayCount)."]
        if let comparison = value.comparison {
            lines += ["Vergleich zum gespeicherten Abruf " + stamp(comparison.previousAt) + ":",
                "HSV-Punkte \(comparison.oldPoints) → \(comparison.newPoints); Tabellenplatz \(comparison.oldRank) → \(comparison.newRank); Δ16 \(comparison.oldGap16) → \(comparison.newGap16).",
                "Platz 16 zuvor: \(comparison.oldPlace16Team), \(comparison.oldPlace16Points) Punkte; jetzt: \(comparison.newPlace16Team), \(comparison.newPlace16Points) Punkte."]
        } else { lines.append("Kein gespeicherter Vergleichsstand für historische Änderungen vorhanden.") }
        for item in value.finished {
            lines += ["Abgeschlossen gemeldet: \(item.fixture.home) – \(item.fixture.away), \(item.fixture.scoreText). \(item.pointsText)"]
            if let effect = item.delta16Effect { lines.append("Isolierter Einfluss auf Δ16: \(effect). Keine addierbare historische Wirkung.") }
            if let fresh = item.newSincePrevious { lines.append(fresh ? "Seit dem vorherigen Abruf neu als abgeschlossen gemeldet." : "Bereits beim vorherigen Abruf als abgeschlossen bekannt.") }
        }
        func bounds(_ label: String, _ b: HSVOutcomeBounds) -> String {
            "\(label): \(b.count) Kombinationen; HSV-Punkte \(b.minHSV)–\(b.maxHSV); Δ16 \(b.min16)–\(b.max16); Δ17 \(b.min17)–\(b.max17); Δ18 \(b.min18)–\(b.max18); Punkterang \(b.bestRank)–\(b.worstRank)."
        }
        if let rest = value.rest { lines.append(bounds("Restlicher Spieltag", rest)) }
        if let today = value.today { lines.append(bounds("Heutige Partien", today)) }
        for item in value.conditional { lines.append(bounds(item.label, item.bounds)) }
        lines.append("Gemeinsame gleichwertige Optima: \(value.optimumCount). Ein Beispiel, keine Prognose:")
        lines += value.optimumExample.map { "\($0.fixture.home) – \($0.fixture.away): \($0.outcome)" }
        return lines
    }
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;")
    }
    private static func stamp(_ value: Date?) -> String { value?.formatted(date: .abbreviated, time: .standard) ?? "nicht erfasst" }
    private static func projectionLines(_ rows: [HSVProjection]) -> [String] {
        rows.map { "\($0.label): HSV \($0.hsvPoints) Pkt. | Δ16 \($0.gap16) | Δ17 \($0.gap17) | Δ18 \($0.gap18) | Punkterang \($0.rankText)" }
    }
    private static func table(headers: [String], rows: [[String]]) -> String {
        let style = " style=\"padding:9px;border:1px solid #d5dbe2;text-align:left;vertical-align:top\""
        return "<table style=\"border-collapse:collapse;width:100%;font-size:15px\"><thead><tr>" + headers.map { "<th" + style + ">" + escape($0) + "</th>" }.joined() + "</tr></thead><tbody>" + rows.map { row in "<tr>" + row.map { "<td" + style + ">" + escape($0) + "</td>" }.joined() + "</tr>" }.joined() + "</tbody></table>"
    }
    private static func projectionHTML(_ rows: [HSVProjection]) -> String {
        table(headers: ["Variante", "HSV Pkt.", "Δ16", "Δ17", "Δ18", "Punkterang"], rows: rows.map { [$0.label, String($0.hsvPoints), String($0.gap16), String($0.gap17), String($0.gap18), $0.rankText] })
    }
    static func header(_ value: String) throws -> String {
        // Validate Unicode scalars: CRLF can be a single Swift Character.
        guard !value.unicodeScalars.contains(where: {
            CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)
        }) else { throw HSVGMError.message("Ungültiger Mailbetreff.") }
        var words: [String] = [], chunk = ""
        for scalar in value.unicodeScalars {
            let next = String(scalar)
            if chunk.utf8.count + next.utf8.count > 30 { words.append("=?UTF-8?B?" + Data(chunk.utf8).base64EncodedString() + "?="); chunk = "" }
            chunk += next
        }
        if !chunk.isEmpty { words.append("=?UTF-8?B?" + Data(chunk.utf8).base64EncodedString() + "?=") }
        return words.joined(separator: "\r\n ")
    }
    func mime() throws -> Data {
        guard recipient == HSVGMOAuth.recipient else { throw HSVGMError.message("Abweichender Empfänger nicht erlaubt.") }
        let boundary = "statbar-mixed-" + UUID().uuidString
        let alternative = "statbar-alt-" + UUID().uuidString
        func encoded(_ value: String) -> String { Data(value.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        let message = ["From: " + HSVGMOAuth.recipient, "To: " + recipient, "Subject: " + (try Self.header(subject)),
            "Date: " + formatter.string(from: Date()), "Message-ID: <" + UUID().uuidString + "@statbar.local>",
            "MIME-Version: 1.0", "Content-Type: multipart/mixed; boundary=\"" + boundary + "\"", "",
            "--" + boundary, "Content-Type: multipart/alternative; boundary=\"" + alternative + "\"", "",
            "--" + alternative, "Content-Type: text/plain; charset=utf-8", "Content-Transfer-Encoding: base64", "", encoded(plain),
            "--" + alternative, "Content-Type: text/html; charset=utf-8", "Content-Transfer-Encoding: base64", "", encoded(html), "--" + alternative + "--", "",
            "--" + boundary, "Content-Type: application/json; name=\"HSV-Spieltagscheck.json\"", "Content-Disposition: attachment; filename=\"HSV-Spieltagscheck.json\"",
            "Content-Transfer-Encoding: base64", "", reportJSON.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]),
            "--" + boundary + "--", ""].joined(separator: "\r\n")
        let data = Data(message.utf8)
        guard data.count < 10_000_000 else { throw HSVGMError.message("Bericht zu groß für diese Versandfunktion.") }
        return data
    }
}
