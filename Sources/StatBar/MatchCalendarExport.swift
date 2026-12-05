import Foundation
import AppKit
import UniformTypeIdentifiers

/// One-off ICS export. UTC start, explicit two-hour planning block, stable UID.
enum MatchCalendarExport {
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
    }
    static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f.string(from: date)
    }
    static func folded(_ line: String) -> String {
        var result = ""
        var bytes = 0
        for scalar in line.unicodeScalars {
            let text = String(scalar)
            let count = text.utf8.count
            if bytes + count > 75 {
                result += "\r\n "
                bytes = 1
            }
            result += text
            bytes += count
        }
        return result
    }
    static func calendar(matches: [Match], now: Date = Date()) -> String {
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//StatBar//OpenLigaDB Calendar//DE", "CALSCALE:GREGORIAN"]
        var seen = Set<String>()
        for match in matches.sorted(by: { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }) {
            guard !match.isFinal, let kickoff = match.kickoff, kickoff > now,
                  seen.insert(match.matchID).inserted else { continue }
            let league = LeagueCatalog.byID(match.league)?.displayName ?? match.league
            let description = "\(league). Daten: OpenLigaDB (ODbL). Geplanter Anstoß, kein bestätigter Spielbeginn. Zwei Stunden sind nur ein Kalender-Planungsblock, keine bestätigte Spieldauer. Einmaliger Export ohne automatische Terminaktualisierung."
            lines += ["BEGIN:VEVENT", "UID:\(escape(match.matchID))@statbar.local", "DTSTAMP:\(stamp(now))",
                "DTSTART:\(stamp(kickoff))", "DTEND:\(stamp(kickoff.addingTimeInterval(7200)))",
                "SUMMARY:\(escape(match.homeTeam + " – " + match.awayTeam))",
                "DESCRIPTION:\(escape(description))", "STATUS:TENTATIVE", "END:VEVENT"]
        }
        lines += ["END:VCALENDAR"]
        return lines.map(folded).joined(separator: "\r\n") + "\r\n"
    }
    @MainActor static func save(matches: [Match], filename: String = "StatBar-Spiele") {
        let now = Date()
        let eligible = matches.filter { !$0.isFinal && ($0.kickoff ?? .distantPast) > now }
        guard !eligible.isEmpty else {
            let alert = NSAlert()
            alert.messageText = "Keine zukünftigen Termine verfügbar"
            alert.informativeText = "Es werden nur Spiele mit einer zukünftigen Anstoßzeit exportiert."
            alert.runModal()
            return
        }
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: "ics") { panel.allowedContentTypes = [type] }
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = filename.replacingOccurrences(of: "/", with: "-") + ".ics"
        panel.message = "Einmaliger Export. Zwei-Stunden-Planungsblöcke; Terminänderungen werden nicht automatisch übernommen."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Data(calendar(matches: eligible, now: now).utf8).write(to: url, options: .atomic) }
        catch { NSAlert(error: error).runModal() }
    }
}
