import Foundation
import AppKit
import Combine

@MainActor
final class MatchBoard: ObservableObject {
    static let shared = MatchBoard()
    static let settingsDidChange = Notification.Name("StatBar.Board.SettingsChanged.v1")
    private let defaults = UserDefaults.standard
    private let pinsKey = "StatBar.MultiPins.v1"
    private let configKey = "StatBar.BoardConfiguration.v1"
    @Published private(set) var pins: [PinnedGame] = []
    @Published private(set) var matches: [Match] = []
    @Published private(set) var health: [SourceFetchHealth] = []
    @Published private(set) var clubs: [ClubBoardItem] = []
    @Published private(set) var clubsLoading = false
    @Published var tab = 0
    @Published var message: String?
    @Published var selectedID: String?
    @Published var config = BoardConfiguration() {
        didSet {
            if let data = try? JSONEncoder().encode(config) { defaults.set(data, forKey: configKey) }
            nextRotation = Date().addingTimeInterval(max(5, config.rotationSeconds))
            NotificationCenter.default.post(name: Self.settingsDidChange, object: nil)
            onSelectionChanged?()
        }
    }
    var onSelectionChanged: (() -> Void)?
    var onRequestRefresh: (() -> Void)?
    var onOpenMatch: ((Match) -> Void)?
    private var timer: Timer?
    private var nextRotation = Date.distantPast
    private var boostID: String?
    private var boostUntil = Date.distantPast
    private var clubGeneration = UUID()

    private init() {
        if let data = defaults.data(forKey: configKey), let value = try? JSONDecoder().decode(BoardConfiguration.self, from: data) { config = value }
        if let data = defaults.data(forKey: pinsKey), let value = try? JSONDecoder().decode([PinnedGame].self, from: data) { pins = value }
        selectedID = defaults.string(forKey: "StatBar.MultiPinSelection.v1") ?? pins.first?.id
        nextRotation = Date().addingTimeInterval(max(5, config.rotationSeconds))
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }
    var activePins: [PinnedGame] {
        let enabled = UserPreferencesManager.shared.enabledLeagues
        return pins.filter { enabled.contains($0.match.league) }
    }
    var selectedMatch: Match? {
        let active = activePins
        if Date() < boostUntil, let id = boostID, let pin = active.first(where: { $0.id == id }) { return pin.match }
        return active.first(where: { $0.id == selectedID })?.match ?? active.first?.match
    }
    var followedSignature: String { UserPreferencesManager.shared.followedTeams.map(\.id).joined(separator: "|") + UserPreferencesManager.shared.enabledLeagues.sorted().joined(separator: "|") }
    func isPinned(_ match: Match) -> Bool { pins.contains { $0.id == match.matchID } }
    private func savePins() {
        if let data = try? JSONEncoder().encode(pins) { defaults.set(data, forKey: pinsKey) }
    }
    @discardableResult func update(matches incoming: [Match], fallback: Match?) -> Match? {
        let previous = matches
        matches = incoming
        if !incoming.isEmpty && !defaults.bool(forKey: "StatBar.MultiPinsMigrated.v1") {
            if pins.isEmpty, let id = UserPreferencesManager.shared.manualFocusMatchID,
               let legacy = incoming.first(where: { $0.matchID == id }) {
                pins.append(PinnedGame(match: legacy, finishedSeenAt: legacy.isFinal ? Date() : nil))
                savePins()
            }
            defaults.set(true, forKey: "StatBar.MultiPinsMigrated.v1")
        }
        var updated = pins.map { pin -> PinnedGame in
            var value = pin
            if let fresh = incoming.first(where: { $0.matchID == pin.id }) {
                value.match = fresh
                if fresh.isFinal && value.finishedSeenAt == nil { value.finishedSeenAt = Date() }
                if !fresh.isFinal { value.finishedSeenAt = nil }
            }
            return value
        }
        updated = MatchBoardLogic.clean(updated, now: Date(), enabled: config.cleanupFinished, minutes: config.retentionMinutes)
        if updated != pins { pins = updated; savePins() }
        if config.prioritizeChanges {
            for fresh in incoming where isPinned(fresh) {
                if let old = previous.first(where: { $0.matchID == fresh.matchID }),
                   OpenLigaFeatures.shouldNotifyScore(previous: old, current: fresh) {
                    boostID = fresh.matchID
                    boostUntil = Date().addingTimeInterval(10)
                    nextRotation = boostUntil.addingTimeInterval(max(5, config.rotationSeconds))
                    break
                }
            }
        }
        Task { health = await OpenLigaDBProvider.shared.healthSnapshot() }
        return selectedMatch ?? fallback
    }
    func pin(_ match: Match) {
        if !isPinned(match) {
            guard pins.count < 30 else { message = "Maximal 30 angeheftete Spiele."; return }
            pins.append(PinnedGame(match: match, finishedSeenAt: match.isFinal ? Date() : nil))
            savePins()
        }
        if selectedID == nil { select(match.matchID) }
        else { onSelectionChanged?() }
    }
    func toggle(_ match: Match) {
        if isPinned(match) { remove(match.matchID) } else { pin(match) }
    }
    func remove(_ id: String) {
        // Removing a bookmark does not cancel an explicit manual notch choice.
        pins.removeAll { $0.id == id }
        boostID = nil
        if selectedID == id { selectedID = activePins.first?.id }
        if pins.isEmpty {
            UserPreferencesManager.shared.manualFocusMatchID = nil
            UserPreferencesManager.shared.autoFocusEnabled = true
        }
        savePins()
        onSelectionChanged?()
    }
    func removeAll() {
        // Clearing bookmarks does not cancel an explicit manual notch choice.
        pins = []
        selectedID = nil
        boostID = nil
        UserPreferencesManager.shared.manualFocusMatchID = nil
        UserPreferencesManager.shared.autoFocusEnabled = true
        savePins()
        onSelectionChanged?()
    }
    func select(_ id: String) {
        selectedID = id
        boostID = nil
        defaults.set(id, forKey: "StatBar.MultiPinSelection.v1")
        nextRotation = Date().addingTimeInterval(max(5, config.rotationSeconds))
        onSelectionChanged?()
    }
    func next() {
        guard let id = MatchBoardLogic.nextID(ids: activePins.map(\.id), current: selectedID) else { return }
        select(id)
    }
    private func tick() {
        let cleaned = MatchBoardLogic.clean(pins, now: Date(), enabled: config.cleanupFinished, minutes: config.retentionMinutes)
        if cleaned != pins {
            pins = cleaned
            savePins()
            onSelectionChanged?()
        }
        if boostID != nil && Date() >= boostUntil {
            boostID = nil
            onSelectionChanged?()
        }
        if SBNotchEventFocus.shared.isPresenting {
            nextRotation = Date().addingTimeInterval(max(5, config.rotationSeconds))
            return
        }
        guard config.rotate, activePins.count > 1, Date() >= nextRotation, Date() >= boostUntil else { return }
        next()
    }
    func open(_ match: Match) { onOpenMatch?(match) }
    func openEvent(id: String, leagueID: String) {
        Task {
            if let found = await OpenLigaDBProvider.shared.matchWithID(id, leagueID: leagueID) {
                open(found)
            } else {
                message = "Die Begegnung ist in der verfügbaren Ligasaison nicht auffindbar."
                MatchBoardWindow.shared.show()
            }
        }
    }
    func healthRefresh() { Task { health = await OpenLigaDBProvider.shared.healthSnapshot() } }
    func refresh() {
        onRequestRefresh?()
        Task { await loadClubs() }
    }
    func loadClubs() async {
        let generation = UUID()
        clubGeneration = generation
        clubsLoading = true
        let teams = UserPreferencesManager.shared.followedTeams
        let leagues = UserPreferencesManager.shared.activeLeagues
        guard !teams.isEmpty else {
            clubs = []
            clubsLoading = false
            health = await OpenLigaDBProvider.shared.healthSnapshot()
            return
        }
        var season: [String: [Match]] = [:]
        var tables: [String: [StandingsRow]] = [:]
        for league in leagues {
            season[league.id] = await OpenLigaDBProvider.shared.seasonMatches(leagueID: league.id)
            tables[league.id] = await OpenLigaDBProvider.shared.fetchStandings(for: league)
            guard clubGeneration == generation else { return }
        }
        var items: [ClubBoardItem] = []
        for team in teams {
            let league = leagues.first { league in
                season[league.id, default: []].contains { OpenLigaIdentity.same($0.homeTeam, team.name) || OpenLigaIdentity.same($0.awayTeam, team.name) }
            }
            let games = league.flatMap { season[$0.id] } ?? []
            let mine = games.filter { OpenLigaIdentity.same($0.homeTeam, team.name) || OpenLigaIdentity.same($0.awayTeam, team.name) }
            let row = league.flatMap { tables[$0.id]?.first { OpenLigaIdentity.same($0.team, team.name) } }
            items.append(ClubBoardItem(team: team, leagueID: league?.id, matches: mine, row: row))
        }
        guard clubGeneration == generation else { return }
        let allGames = season.values.flatMap { $0 }
        let updatedPins = pins.map { pin -> PinnedGame in
            var value = pin
            if let fresh = allGames.first(where: { $0.matchID == pin.id }) {
                value.match = fresh
                if fresh.isFinal && value.finishedSeenAt == nil { value.finishedSeenAt = Date() }
                if !fresh.isFinal { value.finishedSeenAt = nil }
            }
            return value
        }
        if updatedPins != pins { pins = updatedPins; savePins(); onSelectionChanged?() }
        clubs = items
        clubsLoading = false
        health = await OpenLigaDBProvider.shared.healthSnapshot()
    }
}
