import Foundation
import Combine
import AppKit
import UserNotifications

@MainActor
final class HSVAnalysisManager: ObservableObject {
    static let shared = HSVAnalysisManager()
    @Published var config = HSVAnalysisConfiguration() {
        didSet { if let data = try? JSONEncoder().encode(config) { defaults.set(data, forKey: "StatBar.HSVAnalysis.Config.v1") } }
    }
    @Published private(set) var models: [HSVOllamaModel] = []
    @Published private(set) var modelsLoading = false
    @Published private(set) var connection = "Noch nicht geprüft"
    @Published private(set) var busy = false
    @Published private(set) var status = "Bereit"
    @Published private(set) var report: HSVAnalysisReport?
    @Published private(set) var history: [HSVAnalysisReport] = []
    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var work: Task<Void, Never>?
    private var started = false
    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("StatBar/HSV-Spieltagscheck", isDirectory: true)
    }
    private init() {
        if let data = defaults.data(forKey: "StatBar.HSVAnalysis.Config.v1"),
           let value = try? JSONDecoder().decode(HSVAnalysisConfiguration.self, from: data) { config = value }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        history = urls.filter { $0.lastPathComponent.hasPrefix("HSV-") && $0.pathExtension == "json" }
            .compactMap { url in (try? Data(contentsOf: url)).flatMap { try? decoder.decode(HSVAnalysisReport.self, from: $0) } }
            .filter { UUID(uuidString: $0.id) != nil }
            .sorted { $0.createdAt > $1.createdAt }
        report = history.first
    }
    func start() {
        guard !started else { return }; started = true
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.evaluateSchedule() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.evaluateSchedule() } }
        Task { await refreshModels(); evaluateSchedule() }
    }
    func refreshModels() async {
        guard !modelsLoading else { return }
        modelsLoading = true
        defer { modelsLoading = false }
        do {
            models = try await HSVOllamaClient.shared.models(base: config.endpoint)
            if config.model.isEmpty, let first = models.first(where: { ($0.size ?? 0) >= 1_000_000_000 }) ?? models.first { config.model = first.name }
            connection = models.isEmpty ? "Keine geeigneten lokalen Textmodelle gefunden" : "\(models.count) lokale Modellkandidaten gefunden"
        } catch {
            models = []
            connection = "Ollama nicht verfügbar: \(error.localizedDescription)"
        }
    }
    func evaluateSchedule() {
        guard !busy, !modelsLoading else { return }
        let now = Date()
        guard HSVSchedule.due(now: now, config: config,
            completed: defaults.string(forKey: "StatBar.HSVAnalysis.CompletedDay.v1")) else { return }
        let key = HSVSchedule.dayKey(now)
        if defaults.string(forKey: "StatBar.HSVAnalysis.AttemptDay.v1") == key {
            guard defaults.integer(forKey: "StatBar.HSVAnalysis.Attempts.v1") < 3 else { return }
            if let last = defaults.object(forKey: "StatBar.HSVAnalysis.LastAttempt.v1") as? Date,
               now.timeIntervalSince(last) < 1800 { return }
        }
        request(automatic: true)
    }
    func request(automatic: Bool = false) {
        guard !busy else { return }
        if automatic {
            let key = HSVSchedule.dayKey(Date())
            let count = defaults.string(forKey: "StatBar.HSVAnalysis.AttemptDay.v1") == key
                ? defaults.integer(forKey: "StatBar.HSVAnalysis.Attempts.v1") : 0
            defaults.set(key, forKey: "StatBar.HSVAnalysis.AttemptDay.v1")
            defaults.set(count + 1, forKey: "StatBar.HSVAnalysis.Attempts.v1")
            defaults.set(Date(), forKey: "StatBar.HSVAnalysis.LastAttempt.v1")
        }
        busy = true
        work = Task { [weak self] in
            guard let self else { return }
            await self.run(automatic: automatic)
        }
    }
    func cancel() { work?.cancel(); status = "Abbruch angefordert …" }
    func showSaved(_ id: String) { report = history.first { $0.id == id } }
    private func run(automatic: Bool) async {
        let startedAt = Date()
        let scheduledDay = HSVSchedule.dayKey(startedAt)
        defer { busy = false; work = nil }
        do {
            status = "Bundesliga-Daten und Tabelle laden …"
            var input = try await OpenLigaDBProvider.shared.hsvAnalysisInput()
            try Task.checkCancellation()
            if automatic && !input.hasWeekendGames {
                defaults.set(scheduledDay, forKey: "StatBar.HSVAnalysis.CompletedDay.v1")
                status = "Kein Bundesliga-Spiel am zugehörigen Freitag–Sonntag erkannt. Automatik heute übersprungen."
                return
            }
            guard !input.stale else {
                throw HSVAnalysisError.problem("Mindestens ein Quellenabruf ist fehlgeschlagen. Keine neue Analyse aus ungeprüft alten Daten erstellt; letzter gespeicherter Bericht bleibt erhalten.")
            }
            let seasonRecords = await OpenLigaDBProvider.shared.seasonMatches(leagueID: "ger.1")
            try Task.checkCancellation()
            input.tableMatchesCompletedResults = HSVRestMath.tableIsAccountedFor(input.table, season: seasonRecords)
            let baseline = try HSVAnalysisMath.projection(table: input.table, label: "Ausgangstabelle")
            let scenarios = try HSVAnalysisMath.scenarios(input)
            let wishes = try HSVAnalysisMath.wishes(input)
            let phase = HSVSchedule.phase(now: input.assembledAt, fixtures: input.fixtures)
            let previousInput = history.first { saved in
                input.round != nil && saved.input.round == input.round && saved.input.season == input.season
                    && saved.input.assembledAt < input.assembledAt
            }?.input
            let previous = previousInput.map { HSVPriorSnapshot(input: $0) }
            let frozenInput = input
            status = "Gemeinsame Restspieltag-Varianten berechnen …"
            let calculation = Task.detached(priority: .utility) {
                try HSVRestMath.build(input: frozenInput, previous: previous)
            }
            let supplement = try await withTaskCancellationHandler(operation: {
                try await calculation.value
            }, onCancel: { calculation.cancel() })
            try Task.checkCancellation()
            var narrative = HSVRestMath.summary(input: input, supplement: supplement)
            var engine = "Regelbasierte Auswertung · keine KI"
            var note: String?
            let settings = config
            if settings.useOllama {
                if config.model.isEmpty { await refreshModels() }
                let selectedModel = config.model
                do {
                    status = "Lokales Modell formuliert die Einordnung …"
                    struct Context: Encodable {
                        let phase: String
                        let input: HSVAnalysisInput
                        let baseline: HSVProjection
                        let scenarios: [HSVProjection]
                        let wishes: [HSVWish]
                        let supplement: HSVSupplement
                    }
                    let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
                    encoder.outputFormatting = [.sortedKeys]
                    let data = try encoder.encode(Context(phase: phase, input: input, baseline: baseline, scenarios: scenarios, wishes: wishes, supplement: supplement))
                    let prompt = "Erstelle die Einordnung zu diesen berechneten Daten. Datum ist assembledAt, nicht dein Trainingswissen.\n" + String(decoding: data, as: UTF8.self)
                    let answer = try await HSVOllamaClient.shared.analyze(base: settings.endpoint, model: selectedModel, prompt: prompt)
                    try Task.checkCancellation()
                    narrative = answer.text
                    engine = "Ollama · \(selectedModel)"
                    if answer.limited { note = "Die KI-Ausgabe wurde durch ein Längenlimit begrenzt." }
                } catch {
                    if Task.isCancelled { throw CancellationError() }
                    note = "KI nicht verfügbar; regelbasierter Bericht. \(error.localizedDescription)"
                }
            }
            try Task.checkCancellation()
            let value = HSVAnalysisReport(id: UUID().uuidString, createdAt: Date(), phase: phase,
                input: input, baseline: baseline, scenarios: scenarios, wishes: wishes,
                narrative: narrative, engine: engine, note: note, supplement: supplement)
            report = value
            try persist(value)
            history.insert(value, at: 0)
            if automatic || HSVSchedule.due(now: startedAt, config: config, completed: nil) {
                defaults.set(scheduledDay, forKey: "StatBar.HSVAnalysis.CompletedDay.v1")
            }
            status = "Gespeichert: \(engine)"
            if automatic && settings.notifyWhenReady { notify(value) }
        } catch {
            status = Task.isCancelled ? "Analyse abgebrochen. Vorherige gespeicherte Berichte bleiben erhalten." : error.localizedDescription
        }
    }
    private func persist(_ report: HSVAnalysisReport) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: directory.appendingPathComponent("HSV-\(report.id).json"), options: .atomic)
        // Only our own successfully decoded reports are eligible for pruning.
        for old in history.dropFirst(19) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent("HSV-\(old.id).json"))
        }
        history = Array(history.prefix(19))
    }
    private func notify(_ report: HSVAnalysisReport) {
        guard !HSVFanCenter.shared.spoiler else { return }
        let content = UNMutableNotificationContent()
        content.title = "HSV-Spieltagscheck ist fertig"
        content.body = "\(report.phase) · \(report.engine)"
        content.categoryIdentifier = "STATBAR_HSV_ANALYSIS"
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "hsv-analysis-\(report.id)", content: content, trigger: nil)) { error in
            if let error { Log.notifications.error("HSV-Bericht-Mitteilung: \(error.localizedDescription, privacy: .public)") }
        }
    }
    static func fallback(input: HSVAnalysisInput, baseline: HSVProjection, wishes: [HSVWish]) -> String {
        let hsv = input.table.first { OpenLigaIdentity.same($0.name, "Hamburger SV") }!
        var lines = ["Ausgangslage: HSV auf Platz \(hsv.rank) mit \(hsv.points) Punkten aus \(hsv.played) Spielen.",
            "Punkteabstand zu Platz 16: \(baseline.gap16), zu Platz 17: \(baseline.gap17), zu Platz 18: \(baseline.gap18). Negative Werte bedeuten Rückstand."]
        if let own = input.ownGame { lines.append("HSV-Partie: \(own.home) – \(own.away). \(own.state(now: input.assembledAt)).") }
        else { lines.append("Keine HSV-Begegnung im gewählten Spieltagsbestand gefunden.") }
        if wishes.isEmpty { lines.append("Keine weiteren eindeutig zukünftigen Konkurrenzspiele dieses Spieltags für einen isolierten Punktevergleich verfügbar.") }
        else { lines.append("Die Wunschresultate unten maximieren zuerst den Abstand zu Platz 16, dann zu 17 und 18; erst danach zählt der Punkterang nach oben.") }
        lines.append("Alle Varianten gelten jeweils einzeln bei sonst unveränderter Tabelle. Sie sind keine Ergebnisprognosen. Spätere Tordifferenzen sind unbekannt.")
        return lines.joined(separator: "\n\n")
    }
}
