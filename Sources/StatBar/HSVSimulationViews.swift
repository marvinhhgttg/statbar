import AppKit
import SwiftUI
import Combine

// StatBar simulator live basis v2
@MainActor
final class HSVSimulationWindow: NSObject, NSWindowDelegate {
    static let shared = HSVSimulationWindow()
    private var window: NSWindow?
    private let workspace = HSVSimWorkspace()
    var isVisible: Bool { window?.isVisible == true && window?.isMiniaturized == false }
    func isActive(_ session: HSVSimSession) -> Bool { isVisible && workspace.session === session }
    func show(league: HSVSimLeague? = nil) {
        AppDelegate.dismissTransientInterface()
        if let league { workspace.select(league, activate: false) }
        if window == nil {
            let controller = NSHostingController(rootView: HSVSimulationWorkspaceView(workspace: workspace).matchdayScreen().hsvFanSpoilerShield())
            let window = NSWindow(contentViewController: controller)
            window.title = "StatBar – HSV-Spieltags-Simulation"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false; window.delegate = self
            window.setContentSize(NSSize(width: 1140, height: 850)); window.minSize = NSSize(width: 860, height: 560)
            window.center(); self.window = window
        }
        NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil)
        workspace.activateCurrent()
    }
    func windowWillClose(_ notification: Notification) { workspace.cancel(); window?.contentViewController = nil; window = nil }
}
@MainActor
private struct HSVSimulationView: View {
    @ObservedObject var session: HSVSimSession
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            toolbar.background(SBWindowContrastBackdrop())
            HStack {
                if session.loading || session.calculating { ProgressView().controlSize(.small) }
                Text(session.status).sbFont(16).foregroundStyle(.secondary).background(SBWindowContrastBackdrop())
            }
            if session.updateAvailable {
                HStack {
                    Text(session.liveMode ? "Neue Live-Basis verfügbar – deine Eingaben wurden nicht überschrieben." : "Neue Datenbasis verfügbar – deine Eingaben wurden nicht überschrieben.")
                        .sbFont(16)
                    Spacer()
                    Button("Übernehmen und neu rechnen") { session.useLatest() }.disabled(session.loading)
                }.padding(8).background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            }
            if let notice = session.probeNotice { Text(notice).sbFont(14).foregroundStyle(.secondary) }
            if let info = session.carryInfo { Text(info).sbFont(14).foregroundStyle(.secondary) }
            if let error = session.error {
                VStack(alignment: .leading, spacing: 5) {
                    Text(error).sbFont(16).foregroundStyle(.orange).textSelection(.enabled)
                    Button("Ergebnisfortschreibung prüfen …") { confirmFallback() }.disabled(session.loading)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let plan = session.plan {
                        source(plan)
                        if !plan.prerequisites.isEmpty { openGames(plan) }
                        summary
                        target(plan)
                        simulatedTable
                    } else if !session.loading { Text("Noch keine berechenbare Basis geladen.").padding(20) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8)
            }
        }.padding(18)
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            if HSVSimulationWindow.shared.isActive(session) { session.checkForUpdates() }
        }
    }
    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack { title; Spacer(); actions }
            VStack(alignment: .leading, spacing: 8) { title; actions }
        }
    }
    private var title: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(session.league.title) · Spieltags-Simulation").sbFont(22, weight: .semibold)
            Text("Was wäre wenn? Keine Prognose, kein bestätigter Echtzeitstand.").sbFont(14).foregroundStyle(.secondary)
        }
    }
    private var actions: some View {
        HStack(spacing: 8) {
            Picker("Basis", selection: Binding(get: { session.liveMode }, set: { session.load(useLiveBasis: $0) })) {
                Text("Vorläufige Livetabelle").tag(true)
                Text("Nur abgeschlossene Spiele").tag(false)
            }.frame(width: 220).disabled(session.loading)
            Button("Basis aktualisieren") { session.load() }.disabled(session.loading)
            Button("Alle Zielspiele optimal") { session.resetOptimal() }
                .disabled(session.context == nil || session.loading || session.calculating)
            Button("Rest optimal") { session.optimize(apply: true) }
                .buttonStyle(SBButtonStyle(prominent: true)).disabled(session.context == nil || session.loading || session.calculating)
        }
    }
    private func source(_ plan: HSVSimPlan) -> some View {
        GroupBox("\(plan.round). Spieltag · Saison \(plan.snapshot.season)/\(String(plan.snapshot.season + 1).suffix(2))") {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(plan.snapshot.liveBasis ? "VORLÄUFIGE LIVE-BASIS" : "BASIS: ABGESCHLOSSENE SPIELE") · Stand \(plan.snapshot.assembledAt.formatted(date: .abbreviated, time: .standard))")
                    .sbFont(16, weight: .semibold)
                Text(plan.snapshot.basisNote ?? "Datierte Simulatorbasis.")
                Text("Eingefrorener Stand: kein automatisches Überschreiben. Beim Übernehmen neuer Daten bleiben eigene Ausgänge erhalten, soweit die Spiele noch offen und relevant sind. Tatsächliche Endstände ersetzen erledigte Annahmen.")
                Text("Tabellenabruf \(plan.snapshot.tableNetwork.formatted(date: .omitted, time: .standard)) · frühester beteiligter Spielabruf \(plan.snapshot.gamesNetwork.formatted(date: .omitted, time: .standard)). Abrufzeit ist nicht Änderungszeit der Quelle.")
                Link("OpenLigaDB · ODbL 1.0", destination: URL(string: "https://www.openligadb.de/lizenz")!)
            }.sbFont(14).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(5)
        }
    }
    private func openGames(_ plan: HSVSimPlan) -> some View {
        GroupBox("Noch offene Spiele vor/zwischen der Zielrunde · Live-Annahmen sind bereits berücksichtigt") {
            VStack(alignment: .leading, spacing: 9) {
                Text("Im Live-Modus gilt zunächst: Gemeldete Zwischenstände bleiben bis zum Ende bestehen. Andere offene Spiele brauchen deine Auswahl. Jede Änderung ersetzt den bisherigen Beitrag – sie addiert kein zweites Spiel. Manuell gewählte Ausgänge bleiben beim nächsten Übernehmen erhalten, solange die Partie offen ist.")
                    .sbFont(14).foregroundStyle(.secondary)
                ForEach(plan.prerequisites) { fixture in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            fixtureLabel(fixture)
                            if let live = plan.snapshot.liveGames.first(where: { $0.id == fixture.id }) {
                                Text("Gemeldet \(live.text) · \(live.outcome.label) als Bleibt-so-Annahme · Laufend-Status unbestätigt")
                                    .sbFont(14).foregroundStyle(Color.accentColor)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Picker("Angenommener Ausgang", selection: Binding(get: { session.assumptions[fixture.id]?.rawValue ?? -1 },
                            set: { session.setAssumption(fixture.id, value: HSVSimOutcome(rawValue: $0)) })) {
                            Text("Bitte wählen …").tag(-1)
                            ForEach(HSVSimOutcome.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
                        }.frame(width: 205)
                        if plan.snapshot.liveDefaults[fixture.id] != nil {
                            Button("Gemeldeten Stand") { session.restoreReported(fixture.id) }.sbFont(14)
                                .help("Eigene Annahme für diese Partie lösen und den im Snapshot gemeldeten Ausgang verwenden.")
                        }
                    }.padding(5)
                }
            }.padding(5)
        }.disabled(session.loading)
    }
    @ViewBuilder private var summary: some View {
        if let context = session.context, let current = session.evaluation {
            GroupBox("Deine Simulation · Abstand zu Platz \(session.league.boundary) wird für jede Kombination neu bestimmt") {
                VStack(alignment: .leading, spacing: 7) {
                    HSVSimProjectionTable(rows: [context.baseline, context.beforeTarget, current.projection], league: session.league)
                    Text("Δ\(session.league.boundary)-Veränderung zur gewählten Basis: \(signed(current.projection.primaryGap - context.baseline.primaryGap)) Punkte. Punkte auf Platz \(session.league.boundary) im Szenario: \(current.projection.hsvPoints - current.projection.primaryGap).")
                        .sbFont(16)
                    if let optimum = session.optimum {
                        Text("Unter Fixierungen maximal erreichbar: Δ\(session.league.boundary) \(signed(optimum.projection.primaryGap)). \(optimum.examined) Kombinationen geprüft; \(optimum.equivalents) gleichwertige Gesamtoptima.")
                            .sbFont(16).foregroundStyle(.secondary)
                    }
                    Text(session.league.priorityDescription + " Keine erfundenen Torergebnisse oder Wahrscheinlichkeiten.")
                        .sbFont(14).foregroundStyle(.secondary)
                }.padding(5)
            }
        }
    }
    private func target(_ plan: HSVSimPlan) -> some View {
        GroupBox("\(plan.round). Spieltag · Heimsieg / Unentschieden / Auswärtssieg") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Eigene Änderungen werden fixiert. Fix lösen erlaubt neue Optimierung. ‚Alle Zielspiele optimal‘ löst nur die Fixierungen dieser Zielrunde; offene Spielannahmen oben bleiben bestehen.")
                    .sbFont(14).foregroundStyle(.secondary)
                ForEach(plan.target) { fixture in
                    HStack(spacing: 10) {
                        fixtureLabel(fixture)
                        if let selected = session.choices[fixture.id] {
                            Picker("Ausgang", selection: Binding(get: { session.choices[fixture.id] ?? selected }, set: { session.choose(fixture.id, outcome: $0) })) {
                                ForEach(HSVSimOutcome.allCases, id: \.rawValue) { Text($0.label).tag($0) }
                            }.labelsHidden().pickerStyle(.segmented).frame(width: 365)
                            Toggle("Fix", isOn: Binding(get: { session.locked.contains(fixture.id) }, set: { session.setLock(fixture.id, enabled: $0) }))
                                .toggleStyle(.checkbox).frame(width: 55)
                        } else {
                            Text(session.context == nil ? "Wartet auf offene Annahmen" : "Optimum wird berechnet …")
                                .sbFont(14).foregroundStyle(.secondary).frame(width: 430, alignment: .trailing)
                        }
                    }.padding(6)
                    .background(session.league.involves(fixture) ? Color.accentColor.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                }
            }.padding(5)
        }.disabled(session.loading)
    }
    @ViewBuilder private var simulatedTable: some View {
        if let result = session.evaluation {
            GroupBox("SIMULATION · Punkteränge statt vorgetäuschter exakter Platzierung") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sieg/Remis/Niederlage bestimmt keine zukünftigen Tore. Punktgleiche Teams haben Rangspannen. ΔPkt. ist die Nettoänderung gegenüber der gewählten Basis und kann beim Ersetzen einer Live-Führung negativ sein.")
                        .sbFont(14).foregroundStyle(.secondary)
                    LazyVStack(spacing: 4, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(result.rows) { row in
                                HStack {
                                    Text(row.rankText).frame(width: 90, alignment: .leading)
                                    Text(row.name).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(String(row.played)).frame(width: 40, alignment: .trailing)
                                    Text(signed(row.gained)).frame(width: 50, alignment: .trailing)
                                    Text(String(row.points)).frame(width: 60, alignment: .trailing)
                                }.sbFont(16).monospacedDigit().padding(5)
                                .background(OpenLigaIdentity.same(row.name, session.league.hsvName) ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                            }
                        } header: {
                            HStack {
                                Text("Punkterang").frame(width: 90, alignment: .leading)
                                Text("Verein").frame(maxWidth: .infinity, alignment: .leading)
                                Text("Sp.").frame(width: 40, alignment: .trailing)
                                Text("ΔPkt.").frame(width: 50, alignment: .trailing)
                                Text("Punkte").frame(width: 60, alignment: .trailing)
                            }.sbFont(14, weight: .semibold).foregroundStyle(.secondary).padding(5).background(Theme.surface)
                        }
                    }
                }.padding(5)
            }
        }
    }
    private func fixtureLabel(_ fixture: HSVFixture) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(fixture.home) – \(fixture.away)").font(.callout.weight(session.league.involves(fixture) ? .semibold : .regular))
            Text("\(fixture.round.map { "\($0). Spieltag · " } ?? "")\(fixture.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin unbekannt")")
                .sbFont(14).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : String(value) }
    private func confirmFallback() {
        let alert = NSAlert(); alert.alertStyle = .warning; alert.messageText = "Geprüfte Ergebnisfortschreibung versuchen?"
        alert.informativeText = "Nur bei exakt nachweisbarer älterer Quellentabelle werden weitere ausdrücklich gemeldete Endstände nachgetragen. Neuere administrative Wertungen sind nicht bestätigt. Die echte Tabelle bleibt unverändert; relevante Eingaben bleiben erhalten."
        alert.addButton(withTitle: "Prüfen und laden"); alert.addButton(withTitle: "Abbrechen")
        if alert.runModal() == .alertFirstButtonReturn { session.load(allowResultBased: true) }
    }
}

// Each league owns a complete independent in-memory session, including locks,
// basis mode, pending updates and manual assumptions. Switching cancels old work.
@MainActor
final class HSVSimWorkspace: ObservableObject {
    @Published private(set) var league: HSVSimLeague = .men
    let men = HSVSimSession(league: .men)
    let women = HSVSimSession(league: .women)
    var session: HSVSimSession { league == .men ? men : women }
    func select(_ next: HSVSimLeague, activate: Bool = true) {
        guard league != next else { return }
        session.cancel(); league = next
        if activate { activateCurrent() }
    }
    func activateCurrent() {
        let value = session
        if value.plan == nil && !value.loading { value.load() }
        else {
            value.checkForUpdates()
            if value.context != nil && value.optimum == nil {
                value.optimize(apply: value.choices.count != value.league.gamesPerRound)
            }
        }
    }
    func cancel() { men.cancel(); women.cancel() }
}
@MainActor
private struct HSVSimulationWorkspaceView: View {
    @ObservedObject var workspace: HSVSimWorkspace
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Mannschaft").sbFont(16).foregroundStyle(.secondary)
                Picker("Zu simulierende HSV-Mannschaft", selection: Binding(
                    get: { workspace.league }, set: { workspace.select($0) })) {
                    ForEach(HSVSimLeague.allCases) { league in Text(league.title).tag(league) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 300)
                Spacer()
            }.padding(.horizontal, 18).padding(.top, 14).background(SBWindowContrastBackdrop())
            HSVSimulationView(session: workspace.session).id(workspace.league)
        }
    }
}
@MainActor
private struct HSVSimProjectionTable: View {
    let rows: [HSVSimProjection]
    let league: HSVSimLeague
    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text("Variante").frame(maxWidth: .infinity, alignment: .leading)
                cell("HSV Pkt.")
                ForEach(league.comparisonRanks, id: \.self) { cell("Δ\($0)") }
                cell("Punkterang")
            }.foregroundStyle(.secondary)
            ForEach(rows) { row in
                HStack {
                    Text(row.label).frame(maxWidth: .infinity, alignment: .leading)
                    cell(String(row.hsvPoints))
                    ForEach(league.comparisonRanks, id: \.self) { rank in cell(row.gap(at: rank).map { String($0) } ?? "–") }
                    cell(row.rankText)
                }
            }
        }.sbFont(16).monospacedDigit()
    }
    private func cell(_ text: String) -> some View { Text(text).frame(width: 78, alignment: .trailing) }
}
