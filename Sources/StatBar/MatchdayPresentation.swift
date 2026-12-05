import Foundation

enum MatchdayPresentation {
    static func signed(_ value: Int?) -> String {
        guard let value else { return "–" }; return value > 0 ? "+\(value)" : String(value)
    }
    static func score(_ match: Match) -> String {
        match.hasReportedScore ? "\(match.homeScore) : \(match.awayScore)" : "– : –"
    }
    static func state(_ match: Match) -> String {
        if match.isFinal { return "Beendet" }
        if match.hasUnconfirmedStatus { return match.hasReportedScore ? "Gemeldeter Stand" : "Status offen" }
        if match.isLive { return "Gemeldeter Stand" }
        guard match.kickoff != nil else { return "Termin offen" }; return match.scheduledTimeText
    }
    static func sectionSymbol(_ title: String) -> String {
        let t = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
        if t.contains("verein") || t.contains("team") { return "star" }
        if t.contains("mitteilung") || t.contains("benachrichtigung") || t.contains("notification") { return "bell" }
        if t.contains("fokus") || t.contains("focus") { return "scope" }
        if t.contains("darstellung") || t.contains("anzeige") || t.contains("menu") || t.contains("display") { return "rectangle.topthird.inset.filled" }
        if t.contains("liga") || t.contains("wettbewerb") || t.contains("league") { return "sportscourt" }
        if t.contains("diagnos") || t.contains("debug") { return "wrench.and.screwdriver" }
        if t.contains("spiel") || t.contains("konferenz") { return "square.grid.2x2" }
        return "slider.horizontal.3"
    }
}
