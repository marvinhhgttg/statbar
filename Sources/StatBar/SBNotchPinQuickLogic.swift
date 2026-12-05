import Foundation

enum SBNotchPinQuickMode: Equatable {
    case automatic, rotation, fixed(String)
}
enum SBNotchPinQuickLogic {
    static func mode(rotating: Bool, manualID: String?) -> SBNotchPinQuickMode {
        if rotating { return .rotation }
        return manualID.map(SBNotchPinQuickMode.fixed) ?? .automatic
    }
    static func options(_ pins: [PinnedGame]) -> [PinnedGame] {
        pins.enumerated().sorted { left, right in
            switch (left.element.match.kickoff, right.element.match.kickoff) {
            case let (a?,b?) where a != b: return a < b
            case (nil,_?): return false
            case (_?,nil): return true
            default: return left.offset < right.offset
            }
        }.map(\.element)
    }
    static func canChoose(_ match: Match, pins: [PinnedGame], enabled: Set<String>) -> Bool {
        enabled.contains(match.league) && pins.contains { $0.id == match.matchID && $0.match.league == match.league }
    }
    static func next(_ pins: [PinnedGame], current: String?, enabled: Set<String>) -> Match? {
        let active = options(pins).filter { enabled.contains($0.match.league) }
        guard !active.isEmpty else { return nil }
        guard let current, let index = active.firstIndex(where: { $0.id == current }) else { return active.first?.match }
        return active[(index+1) % active.count].match
    }
}
