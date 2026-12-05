import Foundation

/// Home/away order never changes; the outcome is relative to the row's team.
struct ProvisionalLiveScore: Equatable, Sendable {
    enum Outcome: String, Equatable, Sendable {
        case leading, draw, trailing
        var description: String {
            switch self {
            case .leading: return "Führung"
            case .draw: return "Unentschieden"
            case .trailing: return "Rückstand"
            }
        }
    }
    let home: Int
    let away: Int
    let isHomeTeam: Bool
    init?(home: Int, away: Int, isHomeTeam: Bool) {
        guard home >= 0, away >= 0 else { return nil }
        self.home = home; self.away = away; self.isHomeTeam = isHomeTeam
    }
    var text: String { "\(home):\(away)" }
    var outcome: Outcome {
        if home == away { return .draw }
        let ours = isHomeTeam ? home : away
        let theirs = isHomeTeam ? away : home
        return ours > theirs ? .leading : .trailing
    }
}
