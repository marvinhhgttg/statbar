import Foundation
import Combine

// StatBar next HSV notch v1
struct NotchHSVCountdown: Equatable {
    let text: String
    let unit: String
}
enum NotchHSVPolicy {
    static func countdown(until date: Date?, final: Bool = false, now: Date) -> NotchHSVCountdown? {
        guard !final, let date else { return nil }
        let seconds = date.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0, seconds < Double(Int.max / 2) else { return nil }
        let remaining = Int(ceil(seconds))
        if remaining >= 86400 { return NotchHSVCountdown(text: "\(remaining / 86400)T\((remaining / 3600) % 24)h", unit: "in T:h") }
        if remaining >= 3600 { return NotchHSVCountdown(text: String(format: "%d:%02d", remaining / 3600, (remaining / 60) % 60), unit: "in h:m") }
        return NotchHSVCountdown(text: String(format: "%02d:%02d", remaining / 60, remaining % 60), unit: "in m:s")
    }
    static func choose(manual: Match?, games: [Match], league: HSVSimLeague, now: Date) -> Match? {
        if let manual { return manual }
        let own = games.filter { game in
            SBPokalLogic.acceptsHSV(game, league: league) && !game.isFinal
        }
        // A reached planned kickoff is not evidence of a live game. Keep the
        // due fixture briefly so the UI can show a reported score or "offen".
        if let due = own.filter({ game in
            guard let kickoff = game.kickoff else { return false }
            return (0...Double(150 * 60)).contains(now.timeIntervalSince(kickoff))
        }).max(by: { ($0.kickoff ?? .distantPast) < ($1.kickoff ?? .distantPast) }) { return due }
        if let next = own.filter({ ($0.kickoff ?? .distantPast) > now })
            .min(by: { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }) { return next }
        let undated = own.filter { $0.kickoff == nil }
        return undated.count == 1 ? undated.first : nil
    }
}
@MainActor
final class NotchHSVFocus: ObservableObject {
    static let shared = NotchHSVFocus()
    @Published private(set) var manualMatch: Match? = nil
    @Published private(set) var games: [Match] = []
    var onChange: (() -> Void)?
    private let key = "StatBar.Notch.ExplicitMatch.v1"
    private var timer: Timer?
    private var work: Task<Void, Never>?
    private var generation = UUID()
    private var loading = false
    private var lastFetch = Date.distantPast
    private var lastLeague: HSVSimLeague?
    private var league: HSVSimLeague { HSVFanCenter.shared.settings.effectiveLeague }
    private init() {
        if let data = UserDefaults.standard.data(forKey: key) { manualMatch = try? JSONDecoder().decode(Match.self, from: data) }
    }
    func start() {
        guard MatchBoard.shared.config.notchEnabled else { return }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        if league != lastLeague || Date().timeIntervalSince(lastFetch) >= 60 { refresh() }
    }
    func selectManual(_ match: Match) {
        if MatchBoard.shared.config.rotate { MatchBoard.shared.config.rotate = false }
        manualMatch = match
        if let data = try? JSONEncoder().encode(match) { UserDefaults.standard.set(data, forKey: key) }
        onChange?(); refresh(force: true)
        NotchScoreController.shared.revealForSelection()
    }
    func useAutomatic() {
        manualMatch = nil; UserDefaults.standard.removeObject(forKey: key)
        onChange?(); start(); refresh(force: true)
    }
    func releaseIfSelected(_ id: String) { if manualMatch?.matchID == id { useAutomatic() } }
    func ingest(_ incoming: [Match]) {
        SBNotchEventFocus.shared.ingest(incoming)
        guard MatchBoard.shared.config.notchEnabled else { return }
        var merged = Dictionary(uniqueKeysWithValues: games.map { ($0.matchID, $0) })
        for game in incoming { merged[game.matchID] = game }
        games = Array(merged.values); onChange?()
    }
    func resolve(suggested: Match?) -> Match? {
        if let event = SBNotchEventFocus.shared.current() { return event }
        var merged: [String: Match] = [:]
        for game in games { merged[game.matchID] = game }
        if let suggested, merged[suggested.matchID] == nil { merged[suggested.matchID] = suggested }
        let explicit = manualMatch.map { merged[$0.matchID] ?? $0 }
        if MatchBoard.shared.config.rotate, let rotating = MatchBoard.shared.selectedMatch {
            return merged[rotating.matchID] ?? rotating
        }
        let enabled = UserPreferencesManager.shared.enabledLeagues
        let candidates = merged.values.filter { !SBPokalLogic.isCup($0.league) || enabled.contains($0.league) }
        return NotchHSVPolicy.choose(manual: explicit, games: Array(candidates), league: league, now: Date())
    }
    private func refresh(force: Bool = false) {
        guard MatchBoard.shared.config.notchEnabled else { return }
        if !force && (loading || (league == lastLeague && Date().timeIntervalSince(lastFetch) < 55)) { return }
        work?.cancel(); generation = UUID(); let token = generation
        let chosen = league
        var leagues = Set([chosen.rawValue])
        let cup = SBPokalCompetition.paired(with: chosen).rawValue
        if UserPreferencesManager.shared.enabledLeagues.contains(cup) { leagues.insert(cup) }
        if let manualMatch { leagues.insert(manualMatch.league) }
        loading = true; lastFetch = Date(); lastLeague = chosen
        work = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == token { self.loading = false } }
            var collected: [Match] = []
            for id in leagues.sorted() {
                let fetched = await OpenLigaDBProvider.shared.seasonMatches(leagueID: id)
                guard !Task.isCancelled, self.generation == token else { return }
                collected.append(contentsOf: fetched)
            }
            guard self.generation == token else { return }
            var updated = Dictionary(uniqueKeysWithValues: self.games.map { ($0.matchID, $0) })
            for game in collected { updated[game.matchID] = game }
            self.games = Array(updated.values); self.onChange?()
        }
    }
}
