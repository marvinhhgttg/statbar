import Foundation

// Wall-clock distance to the scheduled kickoff, NOT a reported match minute.
enum SBPlannedClockState: Equatable {
    case unavailable, stale, finished, scheduled(Date), before(Int), since(Int), longAgo
    var text: String {
        switch self {
        case .unavailable: return "Spielzeit nicht verfügbar · Termin offen"
        case .stale: return "Zeit nicht bestätigt · gespeicherter Termin"
        case .finished: return "Beendet gemeldet"
        case .scheduled(let date): return "Geplanter Anstoß: " + date.formatted(date: .abbreviated, time: .shortened)
        case .before(let minutes): return "Geplanter Anstoß in \(minutes) Min."
        case .since(0): return "Geplanter Anstoß erreicht · Beginn unbestätigt"
        case .since(let minutes): return "\(minutes) Min. seit geplantem Anstoß"
        case .longAgo: return "Spielzeit nicht verfügbar · Beginn/Ende unbestätigt"
        }
    }
    var notch: String? {
        if case .since(let minutes) = self { return "PLAN+\(minutes)m" }
        return nil
    }
}
enum SBPlannedClockLogic {
    static let help = "Zeit seit dem geplanten Anstoß, keine bestätigte Spielminute. Tatsächlicher Anpfiff, Halbzeit, Unterbrechungen und Nachspielzeit werden daraus nicht abgeleitet. PLAN in der Notch bedeutet geplanter Anstoß."
    static func state(kickoff: Date?, finished: Bool, stale: Bool = false, now: Date = Date()) -> SBPlannedClockState {
        if finished { return .finished }
        if stale { return .stale }
        guard let kickoff, kickoff.timeIntervalSince1970.isFinite, now.timeIntervalSince1970.isFinite else { return .unavailable }
        let elapsed = now.timeIntervalSince(kickoff)
        guard elapsed.isFinite else { return .unavailable }
        if elapsed < -6 * 3600 { return .scheduled(kickoff) }
        if elapsed < 0 { return .before(max(1, Int(ceil(-elapsed / 60)))) }
        if elapsed > 4 * 3600 { return .longAgo }
        return .since(Int(floor(elapsed / 60)))
    }
}
