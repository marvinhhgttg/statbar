import Foundation

// UI identifiers remain stable so existing German league selections survive.
enum LeagueCatalog {
    static let all: [LeagueDefinition] = [
        LeagueDefinition(id: "ger.1", sport: .soccer, displayName: "Bundesliga"),
        LeagueDefinition(id: "ger.2", sport: .soccer, displayName: "2. Bundesliga"),
        LeagueDefinition(id: "ger.1.w", sport: .soccer, displayName: "Frauen-Bundesliga"),
        LeagueDefinition(id: "ger.dfb", sport: .soccer, displayName: "DFB-Pokal Männer"),
        LeagueDefinition(id: "ger.dfb.w", sport: .soccer, displayName: "DFB-Pokal Frauen"),
    ]
    static let defaultLeagueID = "ger.1"
    static func expectedTeamCount(_ id: String) -> Int { SBPokalLogic.isCup(id) ? 0 : (id == FrauenBundesliga.leagueID ? 14 : 18) }
    static func byID(_ id: String) -> LeagueDefinition? { all.first { $0.id == id } }
    static func leagues(for sport: Sport) -> [LeagueDefinition] { all.filter { $0.sport == sport } }
    static var supportedSports: [Sport] { [.soccer] }
}
