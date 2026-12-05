import AppKit
import Combine
import UserNotifications

@MainActor
final class HSVFanCenter: ObservableObject {
    static let shared = HSVFanCenter()
    static let settingsKey = "StatBar.HSVFan.Settings.v1"
    @Published var settings: HSVFanSettings {
        didSet {
            save(settings, key: Self.settingsKey)
            defaults.set(spoiler, forKey: "StatBar.HSVFan.Spoiler.v1")
            if spoiler { SBNotchEventFocus.shared.resumeNormal(); UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
            enableLeagues(); MatchNoticeEngine.shared.preferencesChanged()
            onSelectionChanged?()
            NotificationCenter.default.post(name: MatchBoard.settingsDidChange, object: nil)
            recalculate(); scheduleReminders()
            if oldValue.selection != settings.selection || oldValue.enabled != settings.enabled { refresh(force: true) }
        }
    }
    @Published private(set) var data: [HSVSimLeague: HSVFanData] = [:]
    @Published private(set) var errors: [HSVSimLeague: String] = [:]
    @Published private(set) var wishes: [HSVSimLeague: [HSVFanWish]] = [:]
    @Published private(set) var joint: [HSVSimLeague: HSVFanJoint] = [:]
    @Published private(set) var jointErrors: [HSVSimLeague: String] = [:]
    @Published private(set) var loading = false
    @Published private(set) var calculating = false
    @Published private(set) var history: [HSVFanReview] = []
    @Published private(set) var visitBaseline: [String: HSVFanCheckpoint] = [:]
    var onSelectionChanged: (() -> Void)?
    private let defaults = UserDefaults.standard
    private var catalog: [HSVSimLeague: [Match]] = [:]
    private var previousMatches: [String: Match] = [:]
    private var notchEventSeen: [String: Date] = [:]
    private struct Held: Codable { var match: Match; let seen: Date }
    private var held: [String: Held] = [:]
    private var released: Set<String> = []
    private var anchors: [String: HSVFanRoundAnchor] = [:]
    private var lastVisited: [String: HSVFanCheckpoint] = [:]
    private var visits: Set<String> = []
    private var timer: Timer?
    private var fetch: Task<Void, Never>?
    private var calculation: Task<Void, Never>?
    private var generation = UUID(), calculationGeneration = UUID(), reminderGeneration = UUID()
    private var lastRefresh = Date.distantPast
    private var inFlight: Set<String> = []
    var spoiler: Bool { HSVFanMath.hideResults(enabled: settings.enabled, spoiler: settings.spoiler) }
    private init() {
        var initial = Self.load(HSVFanSettings.self, key: Self.settingsKey) ?? HSVFanSettings()
        if UserDefaults.standard.data(forKey: Self.settingsKey) == nil {
            initial.reminder = UserDefaults.standard.object(forKey: "StatBarNotifyMatchStarting") as? Bool ?? true
            initial.scores = UserDefaults.standard.object(forKey: "StatBarNotifyGoals") as? Bool ?? true
            initial.finals = UserDefaults.standard.object(forKey: "StatBarNotifyFinalScore") as? Bool ?? true
            initial.sound = UserDefaults.standard.object(forKey: "StatBar.Notice.Sound.v2") as? Bool ?? true
        }
        settings = initial
        held = Self.load([String: Held].self, key: "StatBar.HSVFan.Held.v1") ?? [:]
        anchors = Self.load([String: HSVFanRoundAnchor].self, key: "StatBar.HSVFan.Anchors.v1") ?? [:]
        lastVisited = Self.load([String: HSVFanCheckpoint].self, key: "StatBar.HSVFan.Visits.v1") ?? [:]
        history = Self.load([HSVFanReview].self, key: "StatBar.HSVFan.Reviews.v1") ?? []
        released = Set(defaults.stringArray(forKey: "StatBar.HSVFan.Released.v1") ?? [])
        defaults.set(spoiler, forKey: "StatBar.HSVFan.Spoiler.v1")
    }
    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let bytes = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: bytes)
    }
    private func save<T: Encodable>(_ value: T, key: String) {
        if let bytes = try? JSONEncoder().encode(value) { defaults.set(bytes, forKey: key) }
    }
    func start() {
        guard timer == nil else { return }
        if spoiler { SBNotchEventFocus.shared.resumeNormal(); UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
        enableLeagues(); MatchNoticeEngine.shared.preferencesChanged(); refresh(force: true)
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.settings.enabled else { return }
                self.objectWillChange.send(); self.onSelectionChanged?(); self.refresh()
            }
        }
    }
    private func enableLeagues() {
        guard settings.enabled else { return }
        let prefs = UserPreferencesManager.shared
        let leagues = Set(settings.selection.leagues.map(\.rawValue))
        if !leagues.isSubset(of: prefs.enabledLeagues) { prefs.enabledLeagues.formUnion(leagues) }
    }
    func manages(_ match: Match) -> Bool {
        settings.enabled && settings.selection.leagues.contains { league in
            match.league == league.rawValue && (OpenLigaIdentity.same(match.homeTeam, league.hsvName) || OpenLigaIdentity.same(match.awayTeam, league.hsvName))
        }
    }
    func ingest(_ matches: [Match]) {
        for league in settings.selection.leagues {
            var merged = Dictionary(uniqueKeysWithValues: (catalog[league] ?? []).map { ($0.matchID, $0) })
            for game in matches where game.league == league.rawValue { merged[game.matchID] = game }
            catalog[league] = Array(merged.values)
        }
        refresh()
    }
    func focus(fallback: Match?, candidates: [Match], now: Date = Date()) -> Match? {
        guard settings.enabled else { return fallback }
        if settings.focus == .conference {
            let games = MatchBoard.shared.activePins.map(\.match)
            guard settings.rotate, games.count > 1 else { return fallback ?? games.first }
            return games[Int(now.timeIntervalSince1970 / Double(max(5, settings.rotationSeconds))) % games.count]
        }
        let league = settings.effectiveLeague
        let enabled = UserPreferencesManager.shared.enabledLeagues
        let source = (catalog[league] ?? []) + NotchHSVFocus.shared.games + candidates
        let unique = Dictionary(source.map { ($0.matchID, $0) }, uniquingKeysWith: { _, latest in latest })
        let games = unique.values.filter {
            SBPokalLogic.acceptsHSV($0, league: league) && (!SBPokalLogic.isCup($0.league) || enabled.contains($0.league))
        }
        if let active = games.filter({ game in
            !game.isFinal && game.hasReportedScore && !MatchNoticeLogic.isStale(game) && game.kickoff.map { (0...Double(150 * 60)).contains(now.timeIntervalSince($0)) } == true
        }).max(by: { ($0.kickoff ?? .distantPast) < ($1.kickoff ?? .distantPast) }) { return active }
        if let result = held.values.filter({ $0.match.league == league.rawValue && !released.contains($0.match.matchID) && now < HSVFanMath.retentionEnd($0.seen, mode: settings.retention, minutes: settings.retentionMinutes) }).max(by: { ($0.match.kickoff ?? $0.seen) < ($1.match.kickoff ?? $1.seen) }) { return result.match }
        return games.filter { !$0.isFinal && ($0.kickoff ?? .distantPast) > now }.min { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            ?? games.filter { !$0.isFinal && $0.hasUnconfirmedStatus }.max { ($0.kickoff ?? .distantPast) < ($1.kickoff ?? .distantPast) }
    }
    func releaseResults() {
        for value in held.values where value.match.league == settings.effectiveLeague.rawValue { released.insert(value.match.matchID) }
        defaults.set(Array(released.suffix(200)), forKey: "StatBar.HSVFan.Released.v1"); onSelectionChanged?()
    }
    func rank(_ data: HSVFanData) -> Int {
        settings.goal(data.league) == .safety ? settings.boundary(data.league) : settings.target(data.league, rank: data.own?.rank ?? 1)
    }
    func fresh(_ league: HSVSimLeague) -> Bool { NetworkMonitor.shared.isOnline && errors[league] == nil && data[league]?.fresh(now: Date()) == true }
    private func key(_ data: HSVFanData) -> String { "\(data.league.rawValue)|\(data.season)" }
    private func roundKey(_ data: HSVFanData, _ round: Int) -> String { key(data) + "|\(round)" }
    private func checkpoint(_ data: HSVFanData) -> HSVFanCheckpoint { HSVFanCheckpoint(league: data.league, season: data.season, at: Date(), table: data.table, boundary: rank(data)) }
    func beginVisit(_ id: String = "popup") { if visits.isEmpty { visitBaseline = lastVisited }; visits.insert(id) }
    func endVisit(_ id: String = "popup") {
        guard visits.remove(id) != nil else { return }
        for value in data.values where fresh(value.league) { lastVisited[key(value)] = checkpoint(value) }
        save(lastVisited, key: "StatBar.HSVFan.Visits.v1")
    }
    func visitText(_ data: HSVFanData) -> String { HSVFanMath.comparison(visitBaseline[key(data)] ?? lastVisited[key(data)], data: data, boundary: rank(data)) }
    func captureRound(_ league: HSVSimLeague) {
        guard let value = data[league], fresh(league), let round = value.currentRound(now: Date()) else { return }
        let games = value.fixtures.filter { $0.round == round }
        let before = games.count == league.gamesPerRound && games.allSatisfy { !$0.finished && ($0.kickoff ?? .distantPast) > Date() }
        anchors[roundKey(value, round)] = HSVFanRoundAnchor(round: round, checkpoint: checkpoint(value), beforeStart: before)
        save(anchors, key: "StatBar.HSVFan.Anchors.v1"); objectWillChange.send()
    }
    func refresh(force: Bool = false) {
        guard settings.enabled else { fetch?.cancel(); loading = false; return }
        if !force && (loading || Date().timeIntervalSince(lastRefresh) < 60) { return }
        fetch?.cancel(); generation = UUID(); let token = generation
        let leagues = settings.selection.leagues
        loading = true; lastRefresh = Date()
        fetch = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == token { self.loading = false } }
            for league in leagues {
                do {
                    guard NetworkMonitor.shared.isOnline else { throw HSVAnalysisError.problem("Offline: gespeicherter Stand, keine neue Fortschreibung.") }
                    let snapshot = try await OpenLigaDBProvider.shared.hsvSimulationSnapshot(allowResultBased: false, useLiveBasis: true, league: league)
                    let games = await OpenLigaDBProvider.shared.seasonMatches(leagueID: league.rawValue)
                    try Task.checkCancellation()
                    guard self.generation == token, self.settings.selection.leagues.contains(league) else { return }
                    let value = HSVFanData(snapshot), old = self.data[league]
                    self.data[league] = value; self.catalog[league] = games; self.errors[league] = nil
                    self.processGames(games, data: value); self.processBoundary(old, new: value)
                    if let round = value.currentRound(now: Date()), self.anchors[self.roundKey(value, round)] == nil {
                        let games = value.fixtures.filter { $0.round == round }
                        if games.count == league.gamesPerRound && games.allSatisfy({ !$0.finished && ($0.kickoff ?? .distantPast) > Date() }) { self.captureRound(league) }
                    }
                    self.updateReviews(value)
                } catch is CancellationError { return }
                catch { if self.generation == token { self.errors[league] = error.localizedDescription } }
            }
            guard self.generation == token else { return }
            self.recalculate(); self.scheduleReminders(); self.onSelectionChanged?()
        }
    }
    func recalculate() {
        calculation?.cancel(); calculationGeneration = UUID(); let token = calculationGeneration
        wishes = [:]; joint = [:]; jointErrors = [:]
        guard settings.enabled else { calculating = false; return }
        calculating = true
        let inputs = settings.selection.leagues.compactMap { league -> (HSVFanData, Int, HSVFanGoal)? in
            guard let value = data[league], fresh(league) else { return nil }; return (value, rank(value), settings.goal(league))
        }
        calculation = Task { [weak self] in
            guard let self else { return }
            defer { if self.calculationGeneration == token { self.calculating = false } }
            for (value, boundary, goal) in inputs {
                guard let round = value.currentRound(now: Date()) else { continue }
                let now = Date()
                do {
                    let work = Task.detached(priority: .utility) { () throws -> ([HSVFanWish], HSVFanJoint?, String?) in
                        let wishes = try HSVFanMath.wishes(value, round: round, boundary: boundary, goal: goal, now: now)
                        do { return (wishes, try HSVFanMath.joint(value, round: round, boundary: boundary, goal: goal, now: now), nil) }
                        catch { return (wishes, nil, error.localizedDescription) }
                    }
                    let result = try await withTaskCancellationHandler(operation: { try await work.value }, onCancel: { work.cancel() })
                    try Task.checkCancellation()
                    guard self.calculationGeneration == token else { return }
                    self.wishes[value.league] = result.0; self.joint[value.league] = result.1; self.jointErrors[value.league] = result.2
                } catch is CancellationError { return }
                catch { if self.calculationGeneration == token { self.jointErrors[value.league] = error.localizedDescription } }
            }
        }
    }
    private func processGames(_ games: [Match], data: HSVFanData) {
        guard fresh(data.league) else { return }
        let now = Date()
        for game in games where manages(game) && !MatchNoticeLogic.isStale(game) {
            let previousEventSeen = notchEventSeen[game.matchID]; notchEventSeen[game.matchID] = now
            let old = previousMatches[game.matchID]; previousMatches[game.matchID] = game
            if game.isFinal, game.hasReportedScore, let kickoff = game.kickoff, (0...Double(36 * 3600)).contains(now.timeIntervalSince(kickoff)) {
                held[game.matchID] = Held(match: game, seen: held[game.matchID]?.seen ?? now)
            }
            guard let old, let kickoff = game.kickoff, (0...Double(6 * 3600)).contains(now.timeIntervalSince(kickoff)), game.hasReportedScore else { continue }
            let focusEvent = SBNotchEventLogic.isFreshChange(previous: old, seen: previousEventSeen, current: game, now: now)
            let line = "\(data.league.title): \(game.homeTeam) \(game.homeScore):\(game.awayScore) \(game.awayTeam)"
            let state = "\(game.homeScore):\(game.awayScore):\(game.isFinal)"
            if game.isFinal && !old.isFinal && settings.finals {
                notify(id: "final.\(game.matchID).\(state)", title: "HSV-Endstand gemeldet", body: line + "\nDie Quelle meldet die Partie als beendet.", eventMatch: focusEvent ? game : nil, notchEvent: .ended)
            } else if old.homeScore != game.homeScore || old.awayScore != game.awayScore || old.hasReportedScore != game.hasReportedScore {
                if (game.isFinal && settings.finals) || (!game.isFinal && settings.scores) {
                    notify(id: "score.\(game.matchID).\(state)", title: game.isFinal ? "HSV-Endstand korrigiert" : "HSV-Spielstand aktualisiert", body: line + "\nGemeldeter Stand, Live-Status unbestätigt. Korrekturen sind möglich.", eventMatch: focusEvent ? game : nil, notchEvent: SBNotchEventLogic.kind(previous: old, current: game))
                }
            }
        }
        held = held.filter { now.timeIntervalSince($0.value.seen) < 30 * 86400 || settings.retention == .manual }
        save(held, key: "StatBar.HSVFan.Held.v1")
    }
    private func processBoundary(_ old: HSVFanData?, new: HSVFanData) {
        guard settings.competitionAlerts, fresh(new.league), let old, old.season == new.season, Date().timeIntervalSince(old.at) <= 180,
              old.own?.points == new.own?.points, let a = HSVFanMath.index(new.league.hsvName, table: old.table), let b = HSVFanMath.index(new.league.hsvName, table: new.table) else { return }
        let changed = new.fixtures.contains { game in
            guard !new.involves(game), let prior = old.fixtures.first(where: { $0.id == game.id }) else { return false }
            return prior.homeScore != game.homeScore || prior.awayScore != game.awayScore || prior.finished != game.finished
        }
        let boundary = rank(new)
        guard changed, let before = try? HSVFanMath.metric(points: old.table.map(\.points), hsv: a, boundary: boundary),
              let after = try? HSVFanMath.metric(points: new.table.map(\.points), hsv: b, boundary: boundary),
              HSVFanMath.thresholdCrossed(old: before.gap, new: after.gap, threshold: settings.threshold) else { return }
        notify(id: "boundary.\(new.league.rawValue).\(Int(new.at.timeIntervalSince1970)).\(after.gap)", title: "HSV-Abstandsschwelle überschritten", body: "\(new.league.title): Δ\(boundary) nach Konkurrenzmeldungen von \(before.gap) auf \(after.gap). Gewählte Grenze: \(settings.threshold). Vorläufiger Punktevergleich.")
    }
    func reviewText(_ data: HSVFanData, round: Int) -> String {
        let games = data.fixtures.filter { $0.round == round }
        var lines = ["\(data.league.title) · Saison \(data.season) · Spieltag \(round)", "Auswertung zum Abruf \(data.at.formatted(date: .abbreviated, time: .shortened))."]
        if let own = games.first(where: { data.involves($0) }), own.finished, let h = own.homeScore, let a = own.awayScore {
            let home = OpenLigaIdentity.same(own.home, data.league.hsvName)
            let points = h == a ? 1 : ((home ? h > a : a > h) ? 3 : 0)
            lines.append("HSV-Punkteausbeute: \(points). \(own.home) \(h):\(a) \(own.away).")
        } else { lines.append("HSV-Partie noch nicht mit vollständigem Endstand gemeldet.") }
        if let anchor = anchors[roundKey(data, round)] {
            lines.append(anchor.beforeStart ? "Gespeicherter Ausgangsstand vor Rundenbeginn:" : "Teil-Vergleich ab manuell gespeichertem Stand, nicht vor Rundenbeginn:")
            lines.append(HSVFanMath.comparison(anchor.checkpoint, data: data, boundary: rank(data)))
            lines.append("Zwischen diesen Abrufen können auch Nachholspiele anderer Runden liegen.")
        } else { lines.append("Kein gespeicherter Ausgangsstand: keine historischen Platz- oder Abstandsdifferenzen erfunden.") }
        let boundary = rank(data)
        if let hsv = HSVFanMath.index(data.league.hsvName, table: data.table), let current = try? HSVFanMath.metric(points: data.table.map(\.points), hsv: hsv, boundary: boundary) {
            let effects: [(HSVFixture, Int)] = games.compactMap { game in
                guard !data.involves(game), game.finished, let h = game.homeScore, let a = game.awayScore else { return nil }
                var without = data.table.map(\.points)
                let outcome: HSVSimOutcome = h == a ? .draw : (h > a ? .home : .away)
                guard (try? HSVFanMath.apply(outcome, fixture: game, table: data.table, points: &without, sign: -1)) != nil,
                      let metric = try? HSVFanMath.metric(points: without, hsv: hsv, boundary: boundary) else { return nil }
                return (game, current.gap - metric.gap)
            }
            if let effect = effects.max(by: { abs($0.1) < abs($1.1) }), effect.1 != 0 {
                lines.append("Eine Partie mit größtem isoliertem Einfluss auf Δ\(boundary): \(effect.0.home) – \(effect.0.away), \(HSVFanMath.signed(effect.1)). Vergleich mit der Tabelle ohne nur diese Punktevergabe, kein historischer Verlauf und nicht addierbar.")
            } else { lines.append("Keine abgeschlossene Konkurrenzpartie verändert isoliert den gewählten Punkteabstand.") }
        }
        return lines.joined(separator: "\n")
    }
    private func updateReviews(_ data: HSVFanData) {
        guard fresh(data.league) else { return }
        let completed = Set(data.fixtures.compactMap(\.round)).filter { number in
            let games = data.fixtures.filter { $0.round == number }
            return games.count == data.league.gamesPerRound && games.allSatisfy { $0.finished && $0.homeScore != nil && $0.awayScore != nil }
        }.sorted(by: >)
        let ledgerKey = "StatBar.HSVFan.CompletedRounds.v1." + key(data)
        let initialized = defaults.object(forKey: ledgerKey) != nil
        let known = Set(defaults.array(forKey: ledgerKey) as? [Int] ?? [])
        // On cold start, do not manufacture a whole season of historical reports.
        // Afterwards, also detect rounds completed late by a postponed game.
        let newRounds = initialized ? completed.filter { !known.contains($0) } : Array(completed.prefix(1))
        defaults.set(Array(known.union(completed)), forKey: ledgerKey)
        for round in newRounds.reversed() {
            let id = roundKey(data, round)
            guard !history.contains(where: { $0.id == id }) else { continue }
            history.insert(HSVFanReview(id: id, league: data.league, season: data.season, round: round, at: Date(), text: reviewText(data, round: round)), at: 0)
            if initialized && settings.reviewAlerts {
                notify(id: "review.\(id)", title: "HSV-Spieltagsrückblick ist fertig", body: "\(data.league.title) · Spieltag \(round). In der HSV-Zentrale öffnen.")
            }
        }
        history = Array(history.prefix(80)); save(history, key: "StatBar.HSVFan.Reviews.v1")
    }
    private func notify(id: String, title: String, body: String, eventMatch: Match? = nil, notchEvent: SBNotchEventKind? = nil) {
        guard settings.enabled, !spoiler else { return }
        let key = "statbar.hsvfan." + id
        let ledger = defaults.dictionary(forKey: "StatBar.HSVFan.Notified.v1") as? [String: Date] ?? [:]
        guard ledger[key] == nil, !inFlight.contains(key) else { return }; inFlight.insert(key)
        if let eventMatch, let notchEvent { SBNotchEventFocus.shared.enqueue(id: key, match: eventMatch, kind: notchEvent) }
        let c = UNMutableNotificationContent(); c.title = title; c.body = body
        c.categoryIdentifier = "STATBAR_HSV_FAN"; c.userInfo = ["hsvFan": true]
        if settings.sound { c.sound = .default }
        Task {
            defer { inFlight.remove(key) }
            guard !spoiler else { return }
            do {
                try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: key, content: c, trigger: nil))
                var values = defaults.dictionary(forKey: "StatBar.HSVFan.Notified.v1") as? [String: Date] ?? [:]
                values = values.filter { Date().timeIntervalSince($0.value) < 30 * 86400 }; values[key] = Date()
                defaults.set(values, forKey: "StatBar.HSVFan.Notified.v1")
            } catch { Log.notifications.error("HSV-Fan-Mitteilung: \(error.localizedDescription, privacy: .public)") }
        }
    }
    private func scheduleReminders() {
        reminderGeneration = UUID(); let token = reminderGeneration
        let plans: [(String, UNNotificationRequest)] = settings.selection.leagues.compactMap { league in
            guard settings.enabled, settings.reminder, fresh(league), let game = data[league]?.next(now: Date()), let kickoff = game.kickoff else { return nil }
            let fire = kickoff.addingTimeInterval(-Double(max(1, settings.reminderMinutes)) * 60)
            guard fire > Date(), fire.timeIntervalSinceNow <= 7 * 86400 else { return nil }
            let id = "statbar.hsvfan.reminder.\(league.rawValue).\(game.id).\(Int(kickoff.timeIntervalSince1970)).\(settings.reminderMinutes)"
            let c = UNMutableNotificationContent(); c.title = "HSV-Anstoß-Erinnerung"
            c.body = "\(league.title): \(game.home) – \(game.away). Geplant: \(kickoff.formatted(date: .abbreviated, time: .shortened)). Tatsächlicher Beginn unbestätigt."
            c.categoryIdentifier = "STATBAR_HSV_FAN"
            c.userInfo = ["hsvFan": true, "hsvFanLeague": league.rawValue, "hsvFanLead": settings.reminderMinutes, "noticeKind": "reminder", "noticeKickoff": kickoff.timeIntervalSince1970, "noticeFireAt": fire.timeIntervalSince1970]
            if settings.sound { c.sound = .default }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
            parts.calendar = calendar; parts.timeZone = calendar.timeZone
            return (id, UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
        let wanted = Set(plans.map(\.0))
        Task {
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("statbar.hsvfan.reminder.") }
            guard self.reminderGeneration == token else { return }
            let retained = Set(old.filter { request in
                guard self.settings.enabled, self.settings.reminder,
                      let raw = request.content.userInfo["hsvFanLeague"] as? String, let league = HSVSimLeague(rawValue: raw), self.settings.selection.leagues.contains(league),
                      request.content.userInfo["hsvFanLead"] as? Int == self.settings.reminderMinutes, !self.fresh(league),
                      let trigger = request.trigger as? UNCalendarNotificationTrigger, let next = trigger.nextTriggerDate(), next > Date() else { return false }
                return true
            }.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier).filter { !wanted.contains($0) && !retained.contains($0) })
            for (id, request) in plans where !old.contains(where: { $0.identifier == id }) {
                guard self.reminderGeneration == token else { return }
                do { try await center.add(request) } catch { Log.notifications.error("HSV-Erinnerung: \(error.localizedDescription, privacy: .public)") }
            }
        }
    }
    func match(_ fixture: HSVFixture, league: HSVSimLeague) -> Match? { catalog[league]?.first { $0.espnEventID == "oldb:\(fixture.id)" } }
}
