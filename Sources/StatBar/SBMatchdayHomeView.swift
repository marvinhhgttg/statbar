import AppKit
import SwiftUI

@MainActor
struct SBMatchdayHomeView: View {
    var open: ((HSVFixture, HSVSimLeague) -> Void)? = nil
    @ObservedObject private var center = HSVFanCenter.shared
    @State private var showModelInfo = false
    init(open: ((HSVFixture, HSVSimLeague) -> Void)? = nil) { self.open = open }
    private var league: HSVSimLeague { center.settings.effectiveLeague }
    private var goal: Binding<HSVFanGoal> {
        Binding(get: { center.settings.goal(league) }, set: {
            if league == .men { center.settings.menGoal = $0 } else { center.settings.womenGoal = $0 }
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if center.settings.selection == .both {
                Picker("Mannschaft", selection: Binding(get: { league }, set: { center.settings.activeLeague = $0 })) {
                    ForEach(center.settings.selection.leagues) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
            } else { Text(league.title + " · " + league.competition).sbFont(17, weight: .semibold).foregroundStyle(Theme.accent) }
            if !center.settings.enabled {
                Text("Die HSV-Zentrale ist deaktiviert.")
                Button("HSV-Zentrale aktivieren") { center.settings.enabled = true }
            } else if center.spoiler {
                Label("Spoilerschutz aktiv", systemImage: "eye.slash").sbFont(17, weight: .semibold)
                if let data = center.data[league], let next = data.next(now: Date()) {
                    Text(next.home + " – " + next.away).sbFont(16, weight: .semibold)
                    if let date = next.kickoff { Text(date.formatted(date: .complete, time: .shortened)).sbFont(14) }
                }
                Text("Ergebnisse, andere Partien, Tabelle und Bestfall bleiben verborgen.").sbFont(14).foregroundStyle(.secondary)
                Button("Spoilerschutz beenden") { center.settings.spoiler = false }
            } else if let data = center.data[league], let round = SBMatchdayLogic.round(data, now: Date()) {
                matchday(data, round: round)
                optimum(data, round: round)
            } else {
                Text(center.loading ? "Spieltag wird geladen …" : "Noch kein zuordenbarer Spieltag vorhanden.")
                Button("Daten laden") { center.refresh(force: true) }.disabled(center.loading)
            }
        }.onAppear { center.start() }
    }
    private func show(_ game: HSVFixture) {
        guard !center.spoiler else { return }
        if let open { open(game, league) } else { AppDelegate.openFocusedMatchdayFixture(game, league: league) }
    }
    private func matchday(_ data: HSVFanData, round: Int) -> some View {
        GroupBox("Spieltag \(round) · gemeldete Basis") {
            VStack(alignment: .leading, spacing: 7) {
                if let game = SBMatchdayLogic.ownGame(data, round: round) {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(game.home + " – " + game.away).sbFont(17, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                            Text(SBMatchdayLogic.state(game, data: data, now: Date())).sbFont(14).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Text(SBHSVCompactPresentation.score(game)).sbFont(21, weight: .bold).monospacedDigit().fixedSize()
                            .accessibilityLabel("Gemeldeter Spielstand: " + SBHSVCompactPresentation.score(game))
                    }
                    navigation(data, round: round, own: game)
                } else {
                    Text("HSV-Partie dieser Runde fehlt. Keine andere Runde eingesetzt.").foregroundStyle(.orange)
                    navigation(data, round: round, own: nil)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { basisFacts(data); Spacer(minLength: 0); spoilerToggle }
                    VStack(alignment: .leading, spacing: 5) { basisFacts(data); spoilerToggle }
                }
                if !center.fresh(league) {
                    Text(center.errors[league] ?? "Gespeicherte Daten – aktuelle Fortschreibung nicht bestätigt.")
                        .sbFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func basisFacts(_ data: HSVFanData) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let own = data.own { Text("Basis: Platz \(own.rank) · \(own.points) Pkt. · \(own.played) Sp.").sbFont(14) }
            Text("Abruf: " + data.at.formatted(date: .abbreviated, time: .standard)).sbFont(14).foregroundStyle(.secondary)
        }
    }
    private var spoilerToggle: some View {
        Toggle("Spoilerschutz", isOn: $center.settings.spoiler).sbFont(14).fixedSize()
    }
    private func navigation(_ data: HSVFanData, round: Int, own: HSVFixture?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { navigationButtons(data, round: round, own: own) }
            VStack(alignment: .leading, spacing: 6) { navigationButtons(data, round: round, own: own) }
        }
    }
    @ViewBuilder private func navigationButtons(_ data: HSVFanData, round: Int, own: HSVFixture?) -> some View {
        Button("Spieldetails") { if let own { show(own) } }
            .disabled(own == nil || own.flatMap { center.match($0, league: league) } == nil)
        Button("Andere Spiele") { SBUnifiedNavigation.shared.showRound(league, round: round) }
        Button("Tabelle") { SBCommandRouter.perform(.tables, league: league) }
    }
    private func optimum(_ data: HSVFanData, round: Int) -> some View {
        GroupBox("HSV-Ausblick · Rechenbeispiel") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Picker("Ziel", selection: goal) {
                        Text("Absichern").tag(HSVFanGoal.safety)
                        Text("Nach oben").tag(HSVFanGoal.climb)
                    }.pickerStyle(.segmented).frame(maxWidth: 250)
                    Spacer(minLength: 0)
                    Button { showModelInfo.toggle() } label: { Label("Modell erklären", systemImage: "info.circle").labelStyle(.iconOnly) }
                        .buttonStyle(.borderless).help("Zielpriorität und Grenzen des Rechenbeispiels")
                        .popover(isPresented: $showModelInfo) { modelInfo }
                }
                if center.loading || center.calculating {
                    ProgressView("Gemeinsamen Bestfall berechnen …")
                } else if !center.fresh(league) {
                    Text("Kein aktueller Bestfall: Der Rechenstand ist nicht frisch bestätigt.").foregroundStyle(.orange)
                } else if !SBMatchdayLogic.games(data, round: round).isEmpty && SBMatchdayLogic.games(data, round: round).allSatisfy(\.finished) {
                    Text("Diese Runde ist abgeschlossen. Keine offenen Ergebnisse mehr zu optimieren.")
                } else if let result = center.joint[league], result.round == round {
                    if let proof = try? SBMatchdayLogic.proof(data, result: result, boundary: center.rank(data), goal: center.settings.goal(league)) {
                        SBHSVOutcomeWorkspace(data: data, result: result, proof: proof,
                            boundary: center.rank(data), goal: center.settings.goal(league))
                    } else { Text("Berechnung und Datenstand passen noch nicht zusammen. Bitte aktualisieren.").foregroundStyle(.orange) }
                } else { Text(center.jointErrors[league] ?? "Noch kein vollständiges gemeinsames Paket berechnet.").foregroundStyle(.secondary) }
                HStack(spacing: 8) {
                    Button("Selbst durchspielen …") { SBCommandRouter.perform(.simulation, league: league) }
                        .help("Eigenständiger Simulator; dieses Paket wird nicht automatisch übernommen.")
                    Spacer(minLength: 0)
                    Button { center.refresh(force: true) } label: { Label("Aktualisieren", systemImage: "arrow.clockwise").labelStyle(.iconOnly) }
                        .help("Daten aktualisieren").disabled(center.loading)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var modelInfo: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rechenbeispiel, keine Prognose").sbFont(17, weight: .semibold)
            Text(center.settings.goal(league) == .safety
                ? "Zuerst größtmöglicher Punkteabstand zum Vergleichsplatz, danach Punkterang und HSV-Punkte."
                : "Zuerst bestmöglicher Punkterang, danach Punkteabstand zum Vergleichsplatz und HSV-Punkte.")
            Text("Die gemeldete Basis kann vorläufige Zwischenstände enthalten. Der laufende Spielstatus bleibt unbestätigt; Abrufe sind kein sekundengenauer Liveticker.")
            Text("1 = Heimsieg · X = Unentschieden · 2 = Auswärtssieg. Die Felder zeigen HSV-Punkte und Punkteabstand zum Vergleichsplatz. Blau umrahmt ist das Ergebnis des Tabellenbeispiels.")
            Text("Grün: optimal oder gleich gut. Orange: Nebenkriterium schlechter. Rot: Hauptziel schlechter. Pro Vergleich wird nur diese Partie verändert; der Rest des Pakets bleibt gleich.")
            Text("Rangspannen ohne Vorhersage von Tordifferenz und Gleichstandsregeln. Der separate Simulator hat eigene Eingaben und übernimmt dieses Paket nicht automatisch.")
        }.sbFont(14).fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 380)
    }
}

@MainActor
final class SBMatchdayGamesWindow {
    static let shared = SBMatchdayGamesWindow()
    func show(league: HSVSimLeague, round: Int) {
        SBUnifiedNavigation.shared.showRound(league, round: round)
        SBUnifiedWindow.shared.show(section: .games)
    }
    func open(_ fixture: HSVFixture, league: HSVSimLeague) { AppDelegate.openFocusedMatchdayFixture(fixture, league: league) }
}
@MainActor
struct SBMatchdayGamesView: View {
    let league: HSVSimLeague
    let round: Int
    var open: ((Match) -> Void)? = nil
    init(league: HSVSimLeague, round: Int, open: ((Match) -> Void)? = nil) { self.league = league; self.round = round; self.open = open }
    @ObservedObject private var center = HSVFanCenter.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Andere Spiele · Spieltag \(round)").sbFont(22, weight: .semibold)
                Text(league.title + " · " + league.competition).sbFont(16).foregroundStyle(.secondary)
                if let data = center.data[league] {
                    Text("Abruf: " + data.at.formatted(date: .abbreviated, time: .standard)).sbFont(14)
                    if !center.fresh(league) { Text("Gespeicherte Daten – aktuelle Fortschreibung nicht bestätigt.").foregroundStyle(.orange) }
                    let games = SBMatchdayLogic.games(data, round: round, othersOnly: true)
                    if games.isEmpty { Text("Keine anderen Partien dieser Runde im Datenbestand.") }
                    ForEach(games) { game in
                        if let match = center.match(game, league: league) { BoardMatchRow(match: match, open: open) }
                        else {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(game.home + " – " + game.away).sbFont(17, weight: .semibold)
                                Text(SBMatchdayLogic.state(game, data: data, now: Date())).sbFont(14).foregroundStyle(.secondary)
                                Text("Spieldetails noch nicht verfügbar.").sbFont(14).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else { Text("Noch kein Datenbestand für diese Mannschaft vorhanden.") }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }
    }
}
