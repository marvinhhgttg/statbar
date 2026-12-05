import Foundation

enum SBWLinks {
    static func make(_ target: String, league: SBWLeague? = nil, season: Int? = nil, matchID: Int? = nil) -> URL? {
        var c = URLComponents(); c.scheme = "statbar-widget"; c.host = target
        var items: [URLQueryItem] = []
        if let league { items.append(URLQueryItem(name: "league", value: league.rawValue)) }
        if let season { items.append(URLQueryItem(name: "season", value: String(season))) }
        if let matchID { items.append(URLQueryItem(name: "match", value: String(matchID))) }
        c.queryItems = items.isEmpty ? nil : items
        return c.url
    }
}

enum SBWRoute: Equatable, Sendable {
    case table(SBWLeague, Int)
    case match(SBWKey)
    case today(SBWLeague?)
    case hsvCheck(Int, Int?)
    init?(_ url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme == "statbar-widget",
              c.user == nil, c.password == nil, c.port == nil, c.fragment == nil,
              c.path.isEmpty || c.path == "/", let host = c.host else { return nil }
        let items = c.queryItems ?? []
        guard Set(items.map(\.name)).count == items.count,
              items.allSatisfy({ ["league", "season", "match"].contains($0.name) && $0.value != nil }) else { return nil }
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
        let league = values["league"].flatMap(SBWLeague.init(rawValue:))
        if values["league"] != nil && league == nil { return nil }
        switch host {
        case "hsvcheck":
            guard league == .bundesliga, let text = values["season"], let season = Int(text), (2000...2100).contains(season) else { return nil }
            var matchID: Int? = nil
            if let text = values["match"] { guard let number = Int(text), number > 0 else { return nil }; matchID = number }
            self = .hsvCheck(season,matchID)
        case "today":
            guard values["season"] == nil, values["match"] == nil else { return nil }
            self = .today(league)
        case "table":
            guard values.count == 2, let league, !league.isCup,
                  let text = values["season"], let season = Int(text), (2000...2100).contains(season) else { return nil }
            self = .table(league, season)
        case "match":
            guard values.count == 3, let league, let season = values["season"], let match = values["match"],
                  let key = SBWKey("\(league.rawValue)|\(season)|\(match)") else { return nil }
            self = .match(key)
        default: return nil
        }
    }
}
