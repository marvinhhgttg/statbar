import Foundation

// Stable display order only. Persistent pin order and rotation are not edited.
enum SBPinChronology {
    static func ordered(_ pins: [PinnedGame], leagueID: String? = nil) -> [PinnedGame] {
        let matching = pins.filter { leagueID == nil || $0.match.league == leagueID }
        return matching.enumerated().sorted { left, right in
            switch (left.element.match.kickoff, right.element.match.kickoff) {
            case let (a?, b?) where a != b: return a < b
            case (nil, _?): return false
            case (_?, nil): return true
            default: return left.offset < right.offset
            }
        }.map(\.element)
    }
    static func preview(_ pins: [PinnedGame], leagueID: String? = nil, limit: Int?) -> [PinnedGame] {
        let ordered = ordered(pins, leagueID: leagueID)
        return limit.map { Array(ordered.prefix(max(0, $0))) } ?? ordered
    }
    static func label(_ id: String, fallback: String) -> String {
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
