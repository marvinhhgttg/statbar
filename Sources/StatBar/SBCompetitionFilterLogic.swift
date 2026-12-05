import Foundation

// StatBar competition filters v1. View filtering never edits pins or focus.
enum SBCompetitionFilterLogic {
    static func filtered(_ pins: [PinnedGame], leagueID: String?) -> [PinnedGame] {
        guard let leagueID else { return pins }; return pins.filter { $0.match.league == leagueID }
    }
    static func preview(_ pins: [PinnedGame], leagueID: String?, limit: Int?) -> [PinnedGame] {
        let result = filtered(pins, leagueID: leagueID)
        return limit.map { Array(result.prefix(max(0, $0))) } ?? result
    }
    static func count(_ pins: [PinnedGame], leagueID: String?) -> Int { filtered(pins, leagueID: leagueID).count }
    static func changedEnabled(_ current: Set<String>, id: String, on: Bool, supported: Set<String>) -> Set<String> {
        guard supported.contains(id) else { return current }
        var result = current
        if on { result.insert(id) } else { result.remove(id) }
        return result.isEmpty ? current : result
    }
    static func shortName(_ id: String, fallback: String) -> String {
        switch id {
        case "ger.1": return "Bundesliga"
        case "ger.2": return "2. BL"
        case "ger.1.w": return "Frauen-BL"
        case "ger.dfb": return "Pokal M"
        case "ger.dfb.w": return "Pokal F"
        default: return fallback
        }
    }
}
