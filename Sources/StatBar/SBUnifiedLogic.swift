import Foundation

enum SBUnifiedSection: String, CaseIterable, Identifiable {
    case home, games, tables
    var id: String { rawValue }
    var title: String { switch self { case .home: return "Mein HSV"; case .games: return "Spiele"; case .tables: return "Tabellen" } }
    var symbol: String { switch self { case .home: return "house"; case .games: return "soccerball"; case .tables: return "tablecells" } }
}
enum SBUnifiedGamesMode: String, CaseIterable, Identifiable {
    case pinned, all, clubs
    var id: String { rawValue }
    var title: String { switch self { case .pinned: return "Angeheftet"; case .all: return "Alle Spiele"; case .clubs: return "Meine Vereine" } }
}
enum SBUnifiedPeriod: String, CaseIterable, Identifiable {
    case all, open, upcoming, today, finished
    var id: String { rawValue }
    var title: String { switch self { case .all: return "Alle Termine"; case .open: return "Offen & bevorstehend"; case .upcoming: return "Bevorstehend"; case .today: return "Tag"; case .finished: return "Beendet" } }
}
enum SBUnifiedLogic {
    static func tableLeague(_ proposed: String) -> String {
        ["ger.1", "ger.2", "ger.1.w"].contains(proposed) ? proposed : "ger.1"
    }
    static func ordered(_ games: [Match]) -> [Match] {
        games.enumerated().sorted { a,b in
            switch (a.element.kickoff,b.element.kickoff) {
            case let (x?,y?) where x != y: return x < y
            case (nil,_?): return false
            case (_?,nil): return true
            default: return a.offset < b.offset
            }
        }.map(\.element)
    }
    static func merged(_ baseline: [Match], updates: [Match]) -> [Match] {
        var result: [Match] = []; var indices: [String:Int] = [:]
        for game in baseline + updates {
            let key = game.league + "|" + game.matchID
            if let i = indices[key] { result[i] = game }
            else { indices[key] = result.count; result.append(game) }
        }
        return result
    }
    static func filtered(_ games: [Match], leagueID: String?, period: SBUnifiedPeriod,
                         query: String, now: Date = Date(), calendar: Calendar = .current, day: Date? = nil) -> [Match] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return ordered(games.filter { game in
            guard leagueID == nil || game.league == leagueID else { return false }
            if !text.isEmpty {
                let haystack = game.homeTeam + " " + game.awayTeam + " " + (LeagueCatalog.byID(game.league)?.displayName ?? game.league) + " " + (game.stage ?? "")
                guard haystack.localizedStandardContains(text) else { return false }
            }
            switch period {
            case .all: return true
            case .open: return !game.isFinal
            case .finished: return game.isFinal
            case .upcoming: return !game.isFinal && (game.kickoff.map { $0 >= now } ?? true)
            case .today: return SBGameDayFilter.contains(game.kickoff, on: day ?? now, calendar: calendar)
            }
        })
    }
    static func defaultPeriod(_ mode: SBUnifiedGamesMode) -> SBUnifiedPeriod { mode == .pinned ? .all : .open }
}


// StatBar macOS day filter v1: half-open local calendar days, including DST.
enum SBGameDayFilter {
    static func interval(on day: Date, calendar: Calendar = .current) -> DateInterval? {
        calendar.dateInterval(of: .day, for: day)
    }
    static func contains(_ kickoff: Date?, on day: Date, calendar: Calendar = .current) -> Bool {
        guard let kickoff, let interval = interval(on: day, calendar: calendar) else { return false }
        return kickoff >= interval.start && kickoff < interval.end
    }
    static func shifted(_ day: Date, by offset: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: offset, to: day) ?? day
    }
    static func identity(_ game: Match) -> String { game.league + "|" + game.matchID }
}
struct SBGameDayEntry: Identifiable {
    let match: Match
    var id: String { SBGameDayFilter.identity(match) }
}
