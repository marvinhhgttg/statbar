import AppKit
import SwiftUI

@MainActor
struct SBMatchdayHomeView: View {
    var open: ((HSVFixture, HSVSimLeague) -> Void)? = nil
    @ObservedObject private var center = HSVFanCenter.shared
    init(open: ((HSVFixture, HSVSimLeague) -> Void)? = nil) { self.open = open }
    private var league: HSVSimLeague { center.settings.effectiveLeague }
    private var goal: Binding<HSVFanGoal> {
        Binding(get: { center.settings.goal(league) }, set: {
            if league == .men { center.settings.menGoal = $0 } else { center.settings.womenGoal = $0 }
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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
        GroupBox("1 · Spieltagsdetails · Spieltag \(round)") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Datenstand: " + data.at.formatted(date: .abbreviated, time: .standard)).sbFont(14).foregroundStyle(.secondary)
                if !center.fresh(league) {
                    Text(center.errors[league] ?? "Gespeicherte Daten – aktuelle Fortschreibung nicht bestätigt.").sbFont(14).foregroundStyle(.orange)
                }
                if let game = SBMatchdayLogic.ownGame(data, round: round) {
                    Text(game.home + " – " + game.away).sbFont(18, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    Text(SBMatchdayLogic.state(game, data: data, now: Date())).sbFont(14).foregroundStyle(.secondary)
                    navigation(data, round: round, own: game)
                } else {
                    Text("HSV-Partie dieser Runde fehlt. Keine andere Runde eingesetzt.").foregroundStyle(.orange)
                    navigation(data, round: round, own: nil)
                }
                if let own = data.own { Text("Aktuell: Platz \(own.rank) · \(own.points) Punkte · \(own.played) Spiele").sbFont(14) }
                Toggle("Spiel selbst schauen · Spoilerschutz", isOn: $center.settings.spoiler).sbFont(14)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func navigation(_ data: HSVFanData, round: Int, own: HSVFixture?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { navigationButtons(data, round: round, own: own) }
            VStack(alignment: .leading, spacing: 8) { navigationButtons(data, round: round, own: own) }
        }
    }
    @ViewBuilder private func navigationButtons(_ data: HSVFanData, round: Int, own: HSVFixture?) -> some View {
        Button("HSV-Spiel") { if let own { show(own) } }
            .disabled(own == nil || own.flatMap { center.match($0, league: league) } == nil)
        Button("Andere Spiele") { SBMatchdayGamesWindow.shared.show(league: league, round: round) }
        Button("Tabelle") { SBCommandRouter.perform(.tables, league: league) }
    }
    private func optimum(_ data: HSVFanData, round: Int) -> some View {
        GroupBox("2 · Optimal möglich & warum") {
            VStack(alignment: .leading, spacing: 11) {
                Picker("Ziel", selection: goal) {
                    Text("Absichern").tag(HSVFanGoal.safety)
                    Text("Nach oben").tag(HSVFanGoal.climb)
                }.pickerStyle(.segmented)
                Text(center.settings.goal(league).title + " · Vergleich mit Platz \(center.rank(data))").sbFont(14).foregroundStyle(.secondary)
                if center.loading || center.calculating {
                    ProgressView("Gemeinsamen Bestfall berechnen …")
                } else if !center.fresh(league) {
                    Text("Kein aktueller Bestfall: Der Rechenstand ist nicht frisch bestätigt.").foregroundStyle(.orange)
                } else if !SBMatchdayLogic.games(data, round: round).isEmpty && SBMatchdayLogic.games(data, round: round).allSatisfy(\.finished) {
                    Text("Diese Runde ist abgeschlossen. Keine offenen Ergebnisse mehr zu optimieren.")
                } else if let result = center.joint[league], result.round == round {
                    if let proof = try? SBMatchdayLogic.proof(data, result: result, boundary: center.rank(data), goal: center.settings.goal(league)) {
                        best(data, result: result, proof: proof)
                    } else { Text("Berechnung und Datenstand passen noch nicht zusammen. Bitte aktualisieren.").foregroundStyle(.orange) }
                } else { Text(center.jointErrors[league] ?? "Noch kein vollständiges gemeinsames Paket berechnet.").foregroundStyle(.secondary) }
                HStack {
                    Button("Varianten selbst ändern …") { SBCommandRouter.perform(.simulation, league: league) }
                        .help("Eigenständiger Simulator mit eigener Datenbasis und Zielpriorität. Dieses Paket wird nicht automatisch übernommen.")
                    Button { center.refresh(force: true) } label: { Image(systemName: "arrow.clockwise") }
                        .help("Daten aktualisieren").disabled(center.loading)
                }
                Text("Simulator: eigene Basis und Zielpriorität, keine automatische Paketübernahme.").sbFont(14).foregroundStyle(.secondary)
                Text("Gemeinsames Punkte-Modell, keine Prognose. Rangspannen ohne Vorhersage von Tordifferenz und Gleichstandsregeln.").sbFont(14).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func best(_ data: HSVFanData, result: HSVFanJoint, proof: SBMatchdayProof) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("In einem gemeinsamen Bestfall für dieses Ziel:").sbFont(14)
            Text("HSV \(proof.best.points) Punkte · Punkterang \(proof.best.rankText)").sbFont(20, weight: .semibold).foregroundStyle(Theme.accent)
                .fixedSize(horizontal: false, vertical: true)
            Text("Δ\(center.rank(data)): jetzt \(HSVFanMath.signed(proof.current.gap)) → im Paket \(HSVFanMath.signed(proof.best.gap))").sbFont(16, weight: .semibold)
            Text(center.settings.goal(league) == .safety
                ? "Warum optimal? Zuerst wird der Abstand zum Vergleichsplatz maximiert, bei Gleichstand die Punkterangspanne verbessert und danach die HSV-Punktzahl."
                : "Warum optimal? Zuerst wird die Punkterangspanne verbessert, bei Gleichstand der Abstand zum Vergleichsplatz und danach die HSV-Punktzahl.")
                .sbFont(14).fixedSize(horizontal: false, vertical: true)
            Text("Spiele außerhalb dieser Runde bleiben auf dem gemeldeten Basisstand.").sbFont(14).foregroundStyle(.secondary)
            Text("Ein passendes Ergebnispaket").sbFont(17, weight: .semibold)
            let own = proof.reasons.filter { data.involves($0.fixture) }
            ForEach(own) { reason in reasonRow(reason, boundary: center.rank(data)) }
            let important = proof.reasons.filter { !data.involves($0.fixture) && !$0.neutral }
            ForEach(Array(important.prefix(2))) { reason in reasonRow(reason, boundary: center.rank(data)) }
            if proof.reasons.isEmpty { Text("Keine offenen Partien enthalten.").sbFont(14) }
            DisclosureGroup("Alle offenen Partien mit Begründung (\(proof.reasons.count))") {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(proof.reasons) { reason in reasonRow(reason, boundary: center.rank(data)) }
                }
            }
            Text("\(result.count) Kombinationen geprüft · \(result.equivalents) gleichwertige optimale Pakete. Angezeigt wird eines davon.").sbFont(14).foregroundStyle(.secondary)
        }
    }
    private func reasonRow(_ reason: SBMatchdayReason, boundary: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(reason.fixture.home + " – " + reason.fixture.away).sbFont(16, weight: .semibold)
            Text(SBMatchdayLogic.outcome(reason.fixture, reason.chosen)).sbFont(16, weight: .semibold).foregroundStyle(Theme.accent)
            if reason.neutral {
                Text("Bei unverändertem Rest dieses Pakets sind hier alle drei Ausgänge gleichwertig.").sbFont(14).foregroundStyle(.secondary)
            } else {
                Text("Zum Vergleich, wenn nur diese Partie anders ausgeht:").sbFont(14).foregroundStyle(.secondary)
                ForEach(reason.alternatives.filter { $0.outcome != reason.chosen }) { item in
                    Text("\(SBMatchdayLogic.outcome(reason.fixture, item.outcome)): HSV \(item.metric.points) Pkt. · Δ\(boundary) \(HSVFanMath.signed(item.metric.gap)) · Rang \(item.metric.rankText)").sbFont(14)
                }
                if reason.equivalent.count > 1 { Text("In diesem Paket ebenfalls gleichwertig: " + reason.equivalent.filter { $0 != reason.chosen }.map { SBMatchdayLogic.outcome(reason.fixture, $0) }.joined(separator: " oder ")).sbFont(14).foregroundStyle(.secondary) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
final class SBMatchdayGamesWindow {
    static let shared = SBMatchdayGamesWindow()
    private var window: NSWindow?
    func show(league: HSVSimLeague, round: Int) {
        guard !HSVFanCenter.shared.spoiler else { return }
        AppDelegate.dismissTransientInterface()
        let host = NSHostingController(rootView: SBMatchdayGamesView(league: league, round: round).matchdayScreen().hsvFanSpoilerShield())
        if let window { window.contentViewController = host }
        else {
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 760, height: 640)); window.minSize = NSSize(width: 560, height: 420)
            window.center(); self.window = window
        }
        window?.title = "\(league.title) · andere Spiele · Spieltag \(round)"
        NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil)
    }
    func open(_ fixture: HSVFixture, league: HSVSimLeague) {
        guard !HSVFanCenter.shared.spoiler else { return }
        window?.close()
        AppDelegate.openFocusedMatchdayFixture(fixture, league: league)
    }
}
@MainActor
private struct SBMatchdayGamesView: View {
    let league: HSVSimLeague
    let round: Int
    init(league: HSVSimLeague, round: Int) { self.league = league; self.round = round }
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
                        GroupBox {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(game.home + " – " + game.away).sbFont(17, weight: .semibold)
                                Text(SBMatchdayLogic.state(game, data: data, now: Date())).sbFont(14).foregroundStyle(.secondary)
                                Button("Spieldetails öffnen") { SBMatchdayGamesWindow.shared.open(game, league: league) }
                                    .disabled(center.match(game, league: league) == nil)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } else { Text("Noch kein Datenbestand für diese Mannschaft vorhanden.") }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }
    }
}
