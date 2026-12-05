import AppKit
import Combine
import SwiftUI

// StatBar compact current matchday v1.
@MainActor
struct SBHSVCheckScreen: View {
    @ObservedObject private var manager = HSVAnalysisManager.shared
    @State private var tab = 0
    @State private var settingsShown = false
    @State private var reportShown = false
    @State private var mailShown = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack { title; Spacer(minLength: 10); tabs; actions }
                VStack(alignment: .leading, spacing: 8) { title; HStack { tabs; Spacer(); actions } }
            }.background(SBWindowContrastBackdrop())
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 12) {
                    if settingsShown {
                        SBHSVCheckPanel("Einstellungen · Ollama & Automatik", symbol: "slider.horizontal.3") {
                            HSVAnalysisSettings()
                        }.task { await manager.refreshModels() }
                    }
                    if tab == 0 { SBHSVNowPane() }
                    else { archive }
                }.frame(maxWidth: 1400, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.vertical, 3)
            }
        }.padding(16).matchdayScreen().hsvFanSpoilerShield()
    }
    private var title: some View {
        Text("HSV-Spieltagscheck").sbFont(22, weight: .bold)
    }
    private var tabs: some View {
        Picker("Ansicht", selection: $tab) {
            Text("Aktuell").tag(0)
            Text("Berichte").tag(1)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 230)
    }
    private var actions: some View {
        Menu {
            Button("Simulation öffnen …") { HSVSimulationWindow.shared.show() }
            Button("Ollama & Automatik …") { settingsShown.toggle() }
            Divider()
            Button("Neuen KI-/Regelbericht erstellen") { tab = 1; manager.request() }
                .disabled(manager.busy || manager.modelsLoading)
            if manager.busy { Button("Berichterstellung abbrechen") { manager.cancel() } }
        } label: { Label("Mehr", systemImage: "ellipsis.circle") }.fixedSize()
    }
    private var archive: some View {
        VStack(alignment: .leading, spacing: 10) {
            if manager.busy { MatchdayStatus(message: manager.status, busy: true) }
            if !manager.history.isEmpty {
                Picker("Gespeicherter Bericht", selection: Binding(get: { manager.report?.id ?? "" }, set: { manager.showSaved($0); reportShown = false })) {
                    ForEach(manager.history) { item in
                        Text(item.createdAt.formatted(date: .abbreviated, time: .shortened) + " · " + item.phase).tag(item.id)
                    }
                }.frame(maxWidth: 680)
            }
            if let report = manager.report {
                Text("Gespeichert: " + report.createdAt.formatted(date: .abbreviated, time: .shortened) + " · keine Live-Ansicht")
                    .sbFont(14).foregroundStyle(.secondary)
                Text("HSV \(report.baseline.hsvPoints) Pkt. · Abstand Platz 16: \(SBHSVCheckLogic.signed(report.baseline.gap16)) · Punkterang \(report.baseline.rankText)")
                    .sbFont(17, weight: .semibold).monospacedDigit()
                DisclosureGroup("Bericht, Einzelszenarien und Einordnung", isExpanded: $reportShown) {
                    HSVReportBody(report: report).padding(.top, 8)
                }
                DisclosureGroup("Bericht versenden · mit Vorschau und Bestätigung", isExpanded: $mailShown) {
                    HSVReportMailBar(report: report).padding(.top, 6)
                }
            } else {
                Text("Noch kein gespeicherter Bericht. Aktuelle Spielstände sind unter „Aktuell“ unabhängig von einer KI-Analyse verfügbar.")
                    .sbFont(15).foregroundStyle(.secondary)
            }
        }.padding(12).background(SBWindowContrastBackdrop())
    }
}

@MainActor
final class SBHSVNowStore: ObservableObject {
    @Published private(set) var data: HSVFanData?
    @Published private(set) var error: String?
    @Published private(set) var loading = false
    private var generation = UUID()
    private var lastAttempt = Date.distantPast
    static var pauseReason: String? {
        SBHSVNowLogic.pauseReason(enabled: HSVFanCenter.shared.settings.enabled,
            leagueEnabled: UserPreferencesManager.shared.enabledLeagues.contains(HSVSimLeague.men.rawValue),
            spoiler: HSVFanCenter.shared.spoiler, online: NetworkMonitor.shared.isOnline)
    }
    func loop() async {
        let token = UUID(); generation = token; loading = false
        if data == nil, let cached = HSVFanCenter.shared.data[.men] { data = cached }
        while !Task.isCancelled && generation == token {
            await refresh(token: token)
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
        }
    }
    func stop() { generation = UUID(); loading = false }
    func refresh() async { await refresh(token: generation) }
    private func refresh(token: UUID) async {
        guard generation == token, !loading else { return }
        if let pause = Self.pauseReason { error = pause; return }
        guard Date().timeIntervalSince(lastAttempt) >= 15 else { return }
        lastAttempt = Date(); loading = true
        defer { if generation == token { loading = false } }
        do {
            let snapshot = try await OpenLigaDBProvider.shared.hsvSimulationSnapshot(allowResultBased: false, useLiveBasis: true, league: .men)
            try Task.checkCancellation()
            guard generation == token else { return }
            if let pause = Self.pauseReason { error = pause; return }
            let incoming = HSVFanData(snapshot)
            try HSVAnalysisMath.validate(incoming.table)
            data = incoming; error = nil
        } catch is CancellationError { return }
        catch { if generation == token { self.error = error.localizedDescription } }
    }
}

@MainActor
private struct SBHSVNowPane: View {
    @StateObject private var store = SBHSVNowStore()
    @ObservedObject private var center = HSVFanCenter.shared
    @State private var chosenRound: Int?
    @State private var details = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Aktueller Spieltag").sbFont(18, weight: .semibold)
                        Text(status(now: context.date)).sbFont(13).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if store.loading { ProgressView().controlSize(.small) }
                    Button("Aktualisieren") { Task { await store.refresh() } }
                        .disabled(store.loading || SBHSVNowStore.pauseReason != nil)
                }.background(SBWindowContrastBackdrop())
                if center.spoiler { Label("Spoilerschutz aktiv", systemImage: "eye.slash") }
                else if let data = store.data {
                    content(data, now: context.date)
                } else {
                    Text(store.error ?? SBHSVNowStore.pauseReason ?? "Zusammengehörige Spiel- und Tabellendaten werden geladen …")
                        .sbFont(14).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
        .task { await store.loop() }
        .onDisappear { store.stop() }
        .onChange(of: store.data?.season) { _ in chosenRound = nil }
    }
    private func status(now: Date) -> String {
        if let pause = SBHSVNowStore.pauseReason { return pause }
        guard let data = store.data else { return store.loading ? "Daten abrufen …" : "Noch kein bestätigter Datenstand" }
        let stamp = min(data.tableAt, data.gamesAt).formatted(date: .omitted, time: .standard)
        if store.error != nil || !data.fresh(now: now) { return "Letzter Stand \(stamp) · Bewertung pausiert" }
        return "Netzabruf \(stamp) · gemeldete Stände, keine bestätigte Live-Uhr"
    }
    private func canRate(_ data: HSVFanData, now: Date) -> Bool {
        SBHSVNowStore.pauseReason == nil && store.error == nil && data.fresh(now: now)
    }
    @ViewBuilder private func content(_ data: HSVFanData, now: Date) -> some View {
        let round = chosenRound ?? SBMatchdayLogic.round(data, now: now)
        let rating = canRate(data, now: now)
        if let metric = SBHSVNowLogic.metric(data) {
            HStack(spacing: 18) {
                summaryMetric("HSV-Punkte", String(metric.hsvPoints))
                summaryMetric("Abstand zu Platz 16", SBHSVCheckLogic.signed(metric.gap16))
                summaryMetric("Punkterang", metric.rankText)
            }
        }
        if let round {
            HStack {
                Picker("Spieltag", selection: Binding(get: { round }, set: { chosenRound = $0 })) {
                    ForEach(Array(Set(data.fixtures.compactMap(\.round))).sorted(), id: \.self) { number in
                        Text(verbatim: "\(number). Spieltag").tag(number)
                    }
                }.frame(width: 190)
                Spacer()
                Text(verbatim: SBHSVBuild9Presentation.season(data.season) + " · Bundesliga").sbFont(13).foregroundStyle(.secondary)
            }
            Text("Grün günstig · Grau gleichwertig · Orange Nebenkriterium schlechter · Rot Abstand zu Platz 16 schlechter")
                .sbFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    games(data, round: round, now: now, rating: rating).frame(minWidth: 470, maxWidth: .infinity)
                    table(data, fresh: rating).frame(width: 440)
                }.frame(minWidth: 960)
                VStack(alignment: .leading, spacing: 14) {
                    games(data, round: round, now: now, rating: rating)
                    table(data, fresh: rating)
                }
            }
            if rating { conclusion(data, round: round, now: now) }
        } else { Text("Kein Spieltag eindeutig zugeordnet.").sbFont(14).foregroundStyle(.secondary) }
        DisclosureGroup("Daten & Erklärung", isExpanded: $details) {
            VStack(alignment: .leading, spacing: 5) {
                if let error = store.error { Text(error).foregroundStyle(.orange) }
                Text("Zusammengestellt: " + data.at.formatted(date: .abbreviated, time: .standard))
                Text("Tabellenabruf: " + data.tableAt.formatted(date: .abbreviated, time: .standard))
                Text("Frühester Spielabruf: " + data.gamesAt.formatted(date: .abbreviated, time: .standard))
                Text("Bewertung je Partie: Vergleich mit den anderen beiden Ausgängen; alle übrigen gemeldeten Stände bleiben gleich. Keine Siegchance und kein gemeinsames Wunschpaket.")
                Text("Priorität: Abstand zu Platz 16, danach zu 17/18, danach Punkterang. Gemeldete Zwischenstände werden genau einmal berücksichtigt. Endstand-Alternativen sind isolierte Gegenrechnungen, keine historischen Tabellen.")
                Text("Farben: Grün günstig · Grau gleichwertig · Orange Nebenkriterium schlechter · Rot Abstand zu Platz 16 schlechter. Punkteränge sind Spannen bei Punktgleichheit.")
                Text("Die automatische Abfrage läuft, solange die Seite „Aktuell“ geöffnet ist, im Abstand von etwa 60 Sekunden. Abrufpausen und Spoilerschutz werden vor jedem Aktualisierungslauf geprüft; ein bereits laufender Abruf kann noch auslaufen. Kein automatischer KI-Aufruf durch diese Ansicht.")
                if let round {
                    ForEach(SBHSVNowLogic.games(data, round: round)) { game in
                        if let update = game.sourceUpdate { Text(game.home + " – " + game.away + ": " + update) }
                    }
                }
            }.sbFont(13).foregroundStyle(.secondary).textSelection(.enabled).padding(.top, 6)
        }
        Link("Daten: OpenLigaDB · ODbL 1.0", destination: URL(string: "https://www.openligadb.de/lizenz")!)
            .sbFont(12)
    }
    private func summaryMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).sbFont(12).foregroundStyle(.secondary)
            Text(value).sbFont(21, weight: .semibold).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(Theme.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .background(SBWindowContrastBackdrop().clipShape(RoundedRectangle(cornerRadius: 8)))
    }
    private func games(_ data: HSVFanData, round: Int, now: Date, rating: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Partien · HSV zuerst").sbFont(15, weight: .semibold)
            ForEach(SBHSVNowLogic.games(data, round: round)) { game in
                SBHSVNowGameRow(data: data, game: game,
                    evaluation: rating ? (try? SBHSVNowLogic.evaluate(data, game: game, now: now)) : nil,
                    ratingAvailable: rating)
            }
        }
    }
    private func table(_ data: HSVFanData, fresh: Bool) -> some View {
        let rows = data.table.sorted { $0.rank < $1.rank }.map { row in
            StandingsRow(rank: String(row.rank), team: row.name, played: String(row.played), record: "–",
                goalDiff: SBHSVCheckLogic.signed(row.goalDifference), points: String(row.points),
                isMatchTeam: OpenLigaIdentity.same(row.name, "Hamburger SV"),
                isLiveProjection: !data.defaults.isEmpty,
                tableNote: "Dieselbe Datenbasis wie die Spielbewertungen", tableFetchedAt: data.tableAt, isTableFresh: fresh)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(fresh ? "Tabelle · aktuelle Punktebasis" : "Tabelle · letzter gespeicherter Stand").sbFont(15, weight: .semibold)
            Text(data.defaults.isEmpty ? "Abgeschlossene Spiele berücksichtigt" : "Vorläufig · gemeldete Zwischenstände berücksichtigt")
                .sbFont(12).foregroundStyle(.secondary)
            StatBarUnifiedLeagueTable(rows: rows, leagueID: "ger.1", detailed: false, scrollKey: "HSVCheck.Current.\(data.season)", compactGoalDifference: true)
                .frame(height: 620).background(SBWindowContrastBackdrop())
        }
    }
    private func conclusion(_ data: HSVFanData, round: Int, now: Date) -> some View {
        let values = SBHSVNowLogic.games(data, round: round).compactMap { try? SBHSVNowLogic.evaluate(data, game: $0, now: now) }
        let rated = values.filter { $0.current != nil }
        let good = rated.filter { $0.selectedTone == .positive }.count
        let bad = rated.filter { $0.selectedTone == .negative }.count
        return Text("\(rated.count) gemeldete Ausgänge bewertbar · \(good) günstig · \(bad) beim Abstand zu Platz 16 ungünstiger als der beste Ausgang. Einzelvergleiche, nicht addieren.")
            .sbFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
private struct SBHSVNowGameRow: View {
    let data: HSVFanData
    let game: HSVFixture
    let evaluation: SBHSVNowEvaluation?
    let ratingAvailable: Bool
    @State private var expanded = false
    private var phase: SBHSVNowPhase { SBHSVNowLogic.phase(game, data: data) }
    private var tone: SBHSVCheckTone? { evaluation?.selectedTone }
    private var color: Color { tone?.color ?? (data.involves(game) ? Theme.accent : .secondary) }
    private var score: String {
        (phase == .reported || phase == .finished) && SBHSVNowLogic.scoreOutcome(game) != nil ? game.scoreText : "–:–"
    }
    private var state: String {
        switch phase {
        case .finished: return "Endstand gemeldet"
        case .reported: return "Gemeldeter Stand · wenn es so bleibt"
        case .scheduled: return "Geplant: " + (game.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin offen")
        case .unknown: return game.finished ? "Endstand fehlt" : "Spielstatus offen"
        }
    }
    private var badge: String {
        guard let evaluation else { return ratingAvailable ? "Nicht bewertbar" : "Bewertung pausiert" }
        if let tone = evaluation.selectedTone {
            switch tone { case .positive: return "Günstig"; case .neutral: return "Gleichwertig"; case .warning: return "Eher ungünstig"; case .negative: return "Ungünstig" }
        }
        return evaluation.preferred.count == 3 ? "Gleichwertig" : "Ausstehend"
    }
    private var reason: String {
        guard let evaluation else { return "Keine aktuelle Bewertung aus unbestätigten oder veralteten Daten." }
        if let current = evaluation.current {
            let explanation = SBHSVBuild9Presentation.reason(current: current, variants: evaluation.variants)
            return explanation + " · Δ16 \(SBHSVCheckLogic.signed(current.gap16)) · Rang \(current.rankText)"
        }
        if evaluation.preferred.count == 3 { return "Alle drei Ausgänge im Punkte-Modell gleichwertig." }
        return "Für den HSV günstig wäre: " + evaluation.preferred.map { SBMatchdayLogic.outcome(game, $0) }.joined(separator: " / ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 9) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.home + " – " + game.away).sbFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    Text(state).sbFont(12).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(score).sbFont(22, weight: .bold).monospacedDigit().frame(minWidth: 48)
                Text(badge).sbFont(12, weight: .semibold).foregroundStyle(color)
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(color.opacity(0.10), in: Capsule())
            }
            HStack(alignment: .top, spacing: 8) {
                Text(reason).sbFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if evaluation != nil { Button(expanded ? "Weniger" : "Szenarien") { expanded.toggle() }.buttonStyle(.plain).sbFont(12).foregroundStyle(Theme.accent) }
            }
            if expanded, let evaluation {
                VStack(spacing: 3) {
                    ForEach(HSVSimOutcome.allCases, id: \.rawValue) { outcome in
                        let row = evaluation.variants[outcome.rawValue]
                        let selected = outcome == evaluation.selected
                        let optionTone = SBHSVCheckLogic.optionTone(row, among: evaluation.variants)
                        HStack(spacing: 6) {
                            Text(selected ? "▸ " + row.label : row.label).frame(maxWidth: .infinity, alignment: .leading)
                            Text("HSV \(row.hsvPoints)")
                            Text("Δ16 \(SBHSVCheckLogic.signed(row.gap16))")
                            Text("Δ17 \(SBHSVCheckLogic.signed(row.gap17))")
                            Text("Δ18 \(SBHSVCheckLogic.signed(row.gap18))")
                            Text("Rang \(row.rankText)")
                        }.sbFont(12).monospacedDigit().padding(6)
                            .background(optionTone.color.opacity(selected ? 0.18 : 0.06), in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(selected ? optionTone.color : Color.clear, lineWidth: 1))
                    }
                }
            }
        }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
            .background(SBWindowContrastBackdrop().clipShape(RoundedRectangle(cornerRadius: 8)))
            .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3) }
    }
}

@MainActor
struct SBHSVCheckPanel<Content: View>: View {
    let title: String
    let symbol: String
    let content: Content
    init(_ title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.symbol = symbol; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Label(title, systemImage: symbol).sbFont(18, weight: .semibold).foregroundStyle(Theme.accent)
            content
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
        .background(SBWindowContrastBackdrop().clipShape(RoundedRectangle(cornerRadius: 12)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.12), lineWidth: 1))
    }
}
extension SBHSVCheckTone {
    var color: Color {
        switch self { case .positive: return .green; case .neutral: return .secondary; case .warning: return .orange; case .negative: return .red }
    }
    var optionCaption: String {
        switch self { case .positive: return "Günstig / gleich gut"; case .neutral: return "Gleichwertig"; case .warning: return "Nebenkriterium schlechter"; case .negative: return "Abstand 16 schlechter" }
    }
    var symbol: String {
        switch self { case .positive: return "checkmark.circle.fill"; case .neutral: return "equal.circle"; case .warning: return "exclamationmark.circle"; case .negative: return "minus.circle.fill" }
    }
}
