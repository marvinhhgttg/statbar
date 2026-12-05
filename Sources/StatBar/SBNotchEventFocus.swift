import Foundation
import Combine

// Ephemeral UI priority, never persisted as a manual focus or as a pin.
@MainActor
final class SBNotchEventFocus: ObservableObject {
    static let shared = SBNotchEventFocus()
    private var queue = SBNotchEventQueue()
    private var ledger = SBNotchEventLedger()
    @Published private(set) var revision = 0
    private var permitted: Bool { MatchBoard.shared.config.notchEnabled && !HSVFanCenter.shared.spoiler }
    var hasEvent: Bool { permitted && (queue.active != nil || !queue.waiting.isEmpty) }
    var isPresenting: Bool { current() != nil }
    var presentationDescription: String? {
        guard permitted, let active = queue.active, let until = queue.until, Date() < until else { return nil }
        return active.match.homeTeam + " – " + active.match.awayTeam
    }
    func current(now: Date = Date()) -> Match? {
        guard permitted else { queue.clear(); return nil }
        let enabled = UserPreferencesManager.shared.enabledLeagues
        queue.retain { enabled.contains($0.league) && SBNotchEventLogic.presentable($0, now: now) }
        queue.advance(now: now)
        return queue.active?.match
    }
    func enqueue(id: String, match: Match, kind: SBNotchEventKind) {
        let now = Date()
        guard permitted, UserPreferencesManager.shared.enabledLeagues.contains(match.league), SBNotchEventLogic.presentable(match, now: now) else { return }
        guard ledger.accept(id, now: now) else {
            if kind == .goal && queue.refineGoal(id: id, match: match) { revision += 1; NotchHSVFocus.shared.onChange?() }
            return
        }
        queue.enqueue(SBNotchEventItem(id: id, match: match, kind: kind, received: now), now: now)
        revision += 1
        NotchHSVFocus.shared.onChange?()
    }
    func ingest(_ matches: [Match]) {
        guard permitted else { if hasEvent { revision += 1 }; queue.clear(); return }
        queue.ingest(matches, now: Date())
    }
    func hint(for match: Match?) -> String? {
        guard permitted, let match, let event = queue.active, let until = queue.until, Date() < until,
              event.match.matchID == match.matchID, event.match.league == match.league else { return nil }
        if event.kind == .ended && ["n.E.", "n.V."].contains(match.gameClock) { return "ENDE " + match.gameClock }
        return event.kind.hint
    }
    func skip() { queue.skip(now: Date()); revision += 1; NotchHSVFocus.shared.onChange?() }
    func resumeNormal() { queue.clear(); revision += 1; NotchHSVFocus.shared.onChange?() }
}
