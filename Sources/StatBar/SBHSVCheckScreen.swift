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
private enum SBHSVNowStore {
    static var pauseReason: String? {
        guard HSVFanCenter.shared.settings.selection.leagues.contains(.men) else { return "HSV-Männer in der HSV-Zentrale nicht ausgewählt" }
        return SBHSVNowLogic.pauseReason(enabled: HSVFanCenter.shared.settings.enabled,
            leagueEnabled: UserPreferencesManager.shared.enabledLeagues.contains(HSVSimLeague.men.rawValue),
            spoiler: HSVFanCenter.shared.spoiler, online: NetworkMonitor.shared.isOnline)
    }
}

@MainActor
private struct SBHSVNowPane: View {
    @ObservedObject private var center = HSVFanCenter.shared
    @State private var chosenRound: Int?
    @State private var details = false
    @State private var elo: HSVEloModel?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Aktueller Spieltag · HSV-Männer").sbFont(18, weight: .semibold)
                        Text(status(now: context.date)).sbFont(13).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if center.loading { ProgressView().controlSize(.small) }
                    Button("Aktualisieren") { center.refresh(force: true) }
                        .disabled(center.loading || SBHSVNowStore.pauseReason != nil)
                }.background(SBWindowContrastBackdrop())
                if center.spoiler { Label("Spoilerschutz aktiv", systemImage: "eye.slash") }
                else if let data = center.data[.men] {
                    content(data, now: context.date)
                } else {
                    Text(center.errors[.men] ?? SBHSVNowStore.pauseReason ?? "Zusammengehörige Spiel- und Tabellendaten werden geladen …")
                        .sbFont(14).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
        .task { center.start(); center.refresh() }
        .onChange(of: center.data[.men]?.season) { _ in chosenRound = nil }
        .task(id: center.data[.men]?.season) {
            guard let season = center.data[.men]?.season else { return }
            elo = await HSVEloService.shared.model(season: season)
        }
    }
    private func status(now: Date) -> String {
        if let pause = SBHSVNowStore.pauseReason { return pause }
        guard let data = center.data[.men] else { return center.loading ? "Daten abrufen …" : "Noch kein bestätigter Datenstand" }
        let stamp = min(data.tableAt, data.gamesAt).formatted(date: .omitted, time: .standard)
        if center.errors[.men] != nil || !data.fresh(now: now) { return "Letzter Stand \(stamp) · Bewertung pausiert" }
        return "Netzabruf \(stamp) · gemeldete Stände, keine bestätigte Live-Uhr"
    }
    private func canRate(_ data: HSVFanData, now: Date) -> Bool {
        SBHSVNowStore.pauseReason == nil && center.errors[.men] == nil && data.fresh(now: now)
    }
    @ViewBuilder private func content(_ data: HSVFanData, now: Date) -> some View {
        let round = chosenRound ?? SBMatchdayLogic.round(data, now: now)
        let rating = canRate(data, now: now)
        if let hsv = HSVFanMath.index(data.league.hsvName, table: data.table),
           let metric = try? HSVFanMath.metric(points: data.table.map(\.points), hsv: hsv, boundary: center.rank(data)) {
            HStack(spacing: 18) {
                summaryMetric("HSV-Punkte", String(metric.points))
                summaryMetric("Abstand zu Platz \(center.rank(data))", SBHSVCheckLogic.signed(metric.gap))
                summaryMetric("Punkterang", metric.rankText)
            }
        }
        HStack {
            Picker("Ziel (gemeinsam)", selection: Binding(get: { center.settings.menGoal }, set: { center.settings.menGoal = $0 })) {
                Text("Absichern").tag(HSVFanGoal.safety)
                Text("Nach oben").tag(HSVFanGoal.climb)
            }.pickerStyle(.segmented).frame(maxWidth: 340)
        }
        Text(SBHSVUnifiedLiveLogic.policy(goal: center.settings.goal(.men), boundary: center.rank(data), teamCount: data.table.count))
            .sbFont(13).foregroundStyle(.secondary)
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
            Text("Live-Einzelbewertung wie in Mein HSV: Grün günstig · Grau gleichwertig · Orange Nebenziel schlechter · Rot Hauptziel schlechter")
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
                if let error = center.errors[.men] { Text(error).foregroundStyle(.orange) }
                Text("Zusammengestellt: " + data.at.formatted(date: .abbreviated, time: .standard))
                Text("Tabellenabruf: " + data.tableAt.formatted(date: .abbreviated, time: .standard))
                Text("Frühester Spielabruf: " + data.gamesAt.formatted(date: .abbreviated, time: .standard))
                Text("Bewertung je Partie: Vergleich mit den anderen beiden Ausgängen; alle übrigen gemeldeten Stände bleiben gleich. Kein gemeinsames Wunschpaket.")
                Text("Elo-Prognose (Build 22): eigene Elo-Werte aus allen OpenLigaDB-Ergebnissen der letzten vier Spielzeiten in 1. bis 3. Liga, Heimvorteil \(Int(HSVEloModel.homeAdvantage)) Elo-Punkte, Sieg/Remis/Niederlage an den Vorjahren geeicht – dasselbe Modell wie meinhsv.pplx.app. Keine Wettquote; die Bewertungsfarben bleiben davon unberührt.")
                Text("Gemeinsames Ziel und identische Live-Basis aus der HSV-Zentrale. Die Priorität steht oben. Gemeldete Zwischenstände werden genau einmal berücksichtigt. Endstand-Alternativen sind isolierte Gegenrechnungen, keine historischen Tabellen.")
                Text("Farben und Einzelwerte stimmen bei gleichem Spiel mit Mein HSV überein. Das Wunschpaket bleibt ein separat gekennzeichnetes Zukunftsszenario. Punkteränge sind Punktespannen.")
                Text("Kein eigener Abruf dieser Ansicht: Beide aktuellen Fenster beobachten dieselbe HSV-Zentrale und ihre Abruf-/Fehlerstände. Manuelles Aktualisieren wirkt auf beide. Keine garantierte Live-Uhr und kein automatischer KI-Aufruf.")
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
                SBHSVNowGameRow(data: data, game: game, elo: elo,
                    evaluation: rating ? (try? SBHSVUnifiedLiveLogic.evaluate(data, game: game, now: now, boundary: center.rank(data), goal: center.settings.goal(.men))) : nil,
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
        let values = SBHSVNowLogic.games(data, round: round).compactMap { try? SBHSVUnifiedLiveLogic.evaluate(data, game: $0, now: now, boundary: center.rank(data), goal: center.settings.goal(.men)) }
        let rated = values.filter { $0.current != nil }
        let good = rated.filter { $0.selectedTone == .positive }.count
        let bad = rated.filter { $0.selectedTone == .negative }.count
        return Text("\(rated.count) gemeldete Ausgänge bewertbar · \(good) günstig · \(bad) beim gewählten Hauptziel schlechter als der beste Ausgang. Einzelvergleiche auf gemeinsamer Live-Basis, nicht addieren.")
            .sbFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
private struct SBHSVNowGameRow: View {
    let data: HSVFanData
    let game: HSVFixture
    let elo: HSVEloModel?
    let evaluation: SBHSVUnifiedLiveEvaluation?
    let ratingAvailable: Bool
    @State private var expanded = false
    private var phase: SBHSVNowPhase { SBHSVNowLogic.phase(game, data: data) }
    private var color: Color { evaluation?.selectedTone?.color ?? (data.involves(game) ? Theme.accent : .secondary) }
    private var state: String {
        switch phase {
        case .finished: return "Endstand gemeldet · isolierter aktueller Einzelvergleich"
        case .reported: return "Gemeldeter Stand · wenn es so bleibt"
        case .scheduled: return "Geplant: " + (game.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin offen")
        case .unknown: return "Spielstatus offen"
        }
    }
    private var reason: String {
        guard let evaluation else { return "Keine freigegebene aktuelle Einzelbewertung." }
        if let outcome = evaluation.selected, let metric = evaluation.current {
            return evaluation.reason(outcome) + " · HSV \(metric.points) · Δ\(evaluation.boundary) \(HSVFanMath.signed(metric.gap)) · Rang \(metric.rankText)"
        }
        if evaluation.neutral { return "Alle drei Ausgänge auf aktueller Live-Basis gleichwertig." }
        return "Auf Live-Basis günstig: " + evaluation.preferred.map { SBMatchdayLogic.outcome(game, $0) }.joined(separator: " / ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 9) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.home + " – " + game.away).sbFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    Text(state).sbFont(12).foregroundStyle(.secondary)
                    if let text = SBHSVEloPresentation.line(elo, game: game) {
                        Text(verbatim: text).sbFont(12).foregroundStyle(.secondary).monospacedDigit()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text((phase == .reported || phase == .finished) ? game.scoreText : "–:–")
                    .sbFont(22, weight: .bold).monospacedDigit().frame(minWidth: 48)
                Text(evaluation?.badge ?? (ratingAvailable ? "Nicht bewertbar" : "Bewertung pausiert"))
                    .sbFont(12, weight: .semibold).foregroundStyle(color)
                    .padding(.horizontal, 7).padding(.vertical, 4).background(color.opacity(0.10), in: Capsule())
            }
            HStack(alignment: .top, spacing: 8) {
                Text(reason).sbFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if evaluation != nil { Button(expanded ? "Weniger" : "Szenarien") { expanded.toggle() }.buttonStyle(.plain).sbFont(12).foregroundStyle(Theme.accent) }
            }
            if expanded, let evaluation {
                VStack(spacing: 3) {
                    ForEach(HSVSimOutcome.allCases, id: \.rawValue) { outcome in
                        let metric = evaluation.metric(outcome)
                        let selected = outcome == evaluation.selected
                        let tone = evaluation.tone(outcome)
                        HStack(spacing: 6) {
                            Text((selected ? "▸ " : "") + outcome.label).frame(maxWidth: .infinity, alignment: .leading)
                            Text("HSV \(metric.points)")
                            Text("Δ\(evaluation.boundary) \(HSVFanMath.signed(metric.gap))")
                            Text("Rang \(metric.rankText)")
                            Text(HSVFanMath.lowerText(metric, boundary: evaluation.boundary))
                        }.sbFont(12).monospacedDigit().padding(6)
                            .background(tone.color.opacity(selected ? 0.18 : 0.06), in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(selected ? tone.color : Color.clear, lineWidth: 1))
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

// Build 22: kompakte Elo-Zeile je Partie (nur vor Anpfiff), HSV-Spiele aus HSV-Sicht
enum SBHSVEloPresentation {
    static func percent(_ value: Double) -> String { value < 0.005 ? "<1 %" : "\(Int((value * 100).rounded())) %" }
    static func line(_ elo: HSVEloModel?, game: HSVFixture) -> String? {
        guard let elo, !game.finished, game.homeScore == nil || game.awayScore == nil else { return nil }
        let p = elo.probabilities(home: game.home, away: game.away, key: OpenLigaIdentity.canonical)
        if game.involvesHSV {
            let view = p.perspective(homeTeam: OpenLigaIdentity.same(game.home, "Hamburger SV"))
            return "Elo-Prognose HSV: Sieg \(percent(view.win)) · Remis \(percent(view.draw)) · Niederlage \(percent(view.loss))"
        }
        return "Elo-Prognose: 1 \(percent(p.home)) · X \(percent(p.draw)) · 2 \(percent(p.away))"
    }
}
