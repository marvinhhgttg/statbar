import Foundation

enum SBNotchEventKind: String {
    case goal, score, correction, ended
    var hint: String {
        switch self {
        case .goal: return "TOR"
        case .score: return "STAND"
        case .correction: return "KORR."
        case .ended: return "ENDE"
        }
    }
}
struct SBNotchEventItem {
    let id: String
    var match: Match
    var kind: SBNotchEventKind
    var received: Date
}
struct SBNotchEventQueue {
    static let duration: TimeInterval = 30
    static let maxAge: TimeInterval = 180
    static let maxWaiting = 5
    private(set) var active: SBNotchEventItem?
    private(set) var until: Date?
    private(set) var waiting: [SBNotchEventItem] = []
    mutating func refineGoal(id: String, match: Match) -> Bool {
        func same(_ item: SBNotchEventItem) -> Bool {
            item.id == id && item.kind != .goal && item.match.matchID == match.matchID && item.match.league == match.league
                && item.match.homeScore == match.homeScore && item.match.awayScore == match.awayScore && item.match.isFinal == match.isFinal
        }
        if var item = active, same(item) { item.kind = .goal; active = item; return true }
        if let index = waiting.firstIndex(where: same) { waiting[index].kind = .goal; return true }
        return false
    }
    mutating func clear() { active = nil; until = nil; waiting = [] }
    mutating func advance(now: Date) {
        waiting.removeAll { now.timeIntervalSince($0.received) > Self.maxAge }
        if let until, now >= until { active = nil; self.until = nil }
        if active == nil && !waiting.isEmpty { active = waiting.removeFirst(); until = now.addingTimeInterval(Self.duration) }
    }
    mutating func enqueue(_ event: SBNotchEventItem, now: Date) {
        advance(now: now)
        if active?.match.matchID == event.match.matchID && active?.match.league == event.match.league {
            active = event
            // Give an isolated new event a full window, but do not starve other games.
            if waiting.isEmpty { until = now.addingTimeInterval(Self.duration) }
        } else if let index = waiting.firstIndex(where: { $0.match.matchID == event.match.matchID && $0.match.league == event.match.league }) {
            waiting[index] = event
        } else if active == nil { active = event; until = now.addingTimeInterval(Self.duration) }
        else {
            waiting.append(event)
            if waiting.count > Self.maxWaiting { waiting.removeFirst(waiting.count - Self.maxWaiting) }
        }
    }
    mutating func retain(_ predicate: (Match) -> Bool) {
        if let item = active, !predicate(item.match) { active = nil; until = nil }
        waiting.removeAll { !predicate($0.match) }
    }
    private func updated(_ item: SBNotchEventItem, with match: Match) -> SBNotchEventItem {
        var result = item
        if item.match.homeScore != match.homeScore || item.match.awayScore != match.awayScore || item.match.isFinal != match.isFinal {
            result.kind = SBNotchEventLogic.kind(previous: item.match, current: match)
        }
        result.match = match
        return result
    }
    mutating func ingest(_ incoming: [Match], now: Date) {
        var latest: [String: Match] = [:]
        for match in incoming { latest[match.matchID] = match }
        retain { match in
            guard let fresh = latest[match.matchID] else { return true }
            return fresh.league == match.league && SBNotchEventLogic.presentable(fresh, now: now)
        }
        if let item = active, let fresh = latest[item.match.matchID] { active = updated(item, with: fresh) }
        for index in waiting.indices { if let fresh = latest[waiting[index].match.matchID] { waiting[index] = updated(waiting[index], with: fresh) } }
        advance(now: now)
    }
    mutating func skip(now: Date) { active = nil; until = nil; advance(now: now) }
}
enum SBNotchEventLogic {
    static func presentable(_ match: Match, now: Date) -> Bool {
        guard !MatchNoticeLogic.isStale(match), match.hasReportedScore, match.homeScore >= 0, match.awayScore >= 0,
              let kickoff = match.kickoff, kickoff <= now, now.timeIntervalSince(kickoff) <= 6 * 3600 else { return false }
        return true
    }
    static func isFreshChange(previous: Match, seen: Date?, current: Match, now: Date) -> Bool {
        guard let seen, now >= seen, now.timeIntervalSince(seen) <= 180,
              previous.hasReportedScore, presentable(current, now: now),
              previous.matchID == current.matchID, previous.league == current.league else { return false }
        return previous.homeScore != current.homeScore || previous.awayScore != current.awayScore || previous.isFinal != current.isFinal
    }
    static func kind(previous: Match, current: Match) -> SBNotchEventKind {
        if current.isFinal && !previous.isFinal { return .ended }
        if previous.isFinal || current.homeScore < previous.homeScore || current.awayScore < previous.awayScore { return .correction }
        return .score
    }
}

struct SBNotchEventLedger {
    private var seen: [String: Date] = [:]
    mutating func accept(_ id: String, now: Date) -> Bool {
        seen = seen.filter { now.timeIntervalSince($0.value) < 3600 }
        guard seen[id] == nil else { return false }
        seen[id] = now
        return true
    }
}
