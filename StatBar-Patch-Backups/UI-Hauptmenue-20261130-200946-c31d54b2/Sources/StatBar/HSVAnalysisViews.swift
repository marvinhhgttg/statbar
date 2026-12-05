import SwiftUI
import AppKit

@MainActor
final class HSVAnalysisWindow {
    static let shared = HSVAnalysisWindow()
    private var window: NSWindow?
    func show() {
        HSVAnalysisManager.shared.start()
        if window == nil {
            let hosting = NSHostingController(rootView: HSVAnalysisView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "HSV – KI-Spieltagscheck"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 1120, height: 800))
            window.minSize = NSSize(width: 800, height: 540)
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
struct HSVQuickAnalysisButton: View {
    @ObservedObject private var manager = HSVAnalysisManager.shared
    var body: some View {
        HStack {
            Button("HSV-KI-Spieltagscheck …") { HSVAnalysisWindow.shared.show() }
            if manager.busy { ProgressView().controlSize(.small) }
            else if let report = manager.report { Text(report.createdAt, style: .date).font(.callout).foregroundStyle(.secondary) }
        }
    }
}

@MainActor
struct HSVAnalysisView: View {
    @ObservedObject private var manager = HSVAnalysisManager.shared
    @State private var settingsShown = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MatchdayHSVToolbar(settingsShown: $settingsShown)
            MatchdayStatus(message: manager.status, busy: manager.busy)
            HSVReportMailBar(report: manager.report)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if settingsShown { GroupBox("Ollama und Automatik") { HSVAnalysisSettings() } }
                    if !manager.history.isEmpty {
                        HStack(spacing: 12) {
                            Label("Gespeicherte Berichte", systemImage: "clock.arrow.circlepath").font(.callout).foregroundStyle(.secondary)
                            Spacer(minLength: 6)
                            Picker("Bericht", selection: Binding(get: { manager.report?.id ?? "" }, set: { manager.showSaved($0) })) {
                                ForEach(manager.history) { item in
                                    Text("\(item.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(item.phase) · \(item.engine)").tag(item.id)
                                }
                            }.labelsHidden().frame(maxWidth: 560)
                        }
                    }
                    if let report = manager.report { HSVReportBody(report: report) }
                    else {
                        VStack(spacing: 14) {
                            Image(systemName: "sportscourt").font(.system(size: 36)).foregroundStyle(.secondary)
                            Text("Dein erster Spieltagscheck").font(.title3.weight(.semibold))
                            Text("Erstelle einen Bericht mit deinem lokalen Ollama-Modell. Ohne KI bleibt eine klar gekennzeichnete regelbasierte Auswertung möglich.")
                                .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
                            Button("Ollama und Modell prüfen") { settingsShown = true; Task { await manager.refreshModels() } }
                                .buttonStyle(.bordered).disabled(manager.modelsLoading || manager.busy)
                        }.frame(maxWidth: .infinity).padding(.vertical, 44)
                    }
                }.frame(maxWidth: 1120, alignment: .leading).frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 4).padding(.horizontal, 2)
            }
        }.padding(22).matchdayScreen().hsvFanSpoilerShield()
        .task { await manager.refreshModels() }
    }
}

@MainActor
struct HSVAnalysisSettings: View {
    @ObservedObject private var manager = HSVAnalysisManager.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Lokales Ollama-Modell für die sprachliche Einordnung nutzen", isOn: $manager.config.useOllama)
            HStack {
                Text("Ollama:")
                TextField("http://127.0.0.1:11434", text: $manager.config.endpoint)
                    .textFieldStyle(.roundedBorder)
                Button("Modelle prüfen") { Task { await manager.refreshModels() } }
                    .disabled(manager.modelsLoading)
            }
            Picker("Lokales Modell", selection: $manager.config.model) {
                Text("Kein Modell gewählt").tag("")
                if !manager.config.model.isEmpty && !manager.models.contains(where: { $0.name == manager.config.model }) {
                    Text("Gespeichert: \(manager.config.model)").tag(manager.config.model)
                }
                ForEach(manager.models) { model in
                    Text("\(model.name) · \(String(format: "%.1f", Double(model.size ?? 0) / 1_000_000_000)) GB").tag(model.name)
                }
            }
            Text(manager.connection).font(.callout).foregroundStyle(.secondary)
            Text("Nur Loopback-Adressen. Keine Modell-Downloads und keine Änderungen an Ollamas Start-, Server- oder Origins-Einstellungen. Erkannte Cloud-Modelle werden abgewiesen. Das gewählte Modell kann CPU/RAM beanspruchen.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Toggle("An Spieltagswochenenden automatisch erstellen", isOn: $manager.config.automatic)
            HStack {
                day("Freitag", 6); day("Samstag", 7); day("Sonntag", 1)
                Spacer()
                Stepper("\(String(format: "%02d", manager.config.hour)) Uhr", value: $manager.config.hour, in: 0...23)
                Stepper("\(String(format: "%02d", manager.config.minute)) Min.", value: $manager.config.minute, in: 0...59)
            }
            Toggle("Bei fertigem automatischem Bericht eine Mitteilung anzeigen", isOn: $manager.config.notifyWhenReady)
            Text("Zeitzone Europe/Berlin. Standard: Fr/Sa/So 07:00. App muss laufen; verpasste Uhrzeit wird am selben Tag nach Aufwachen/App-Start nachgeholt. Keine rückwirkende Serie alter Berichte. Bei Quellenfehlern höchstens drei automatische Versuche pro Tag, frühestens alle 30 Minuten. Englische Wochen bekommen keine zusätzlichen Wochentage.")
                .font(.callout).foregroundStyle(.secondary)
            Text("Automatik überspringt Wochenenden ohne erkannte Bundesliga-Partie Fr–So. Ollama-Ausfall: klar gekennzeichneter regelbasierter Bericht. Quellenfehler: alten Bericht behalten. Bestehende E-Mail-Automatisierungen bleiben unverändert.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .disabled(manager.busy)
    }
    private func day(_ label: String, _ weekday: Int) -> some View {
        Toggle(label, isOn: Binding(get: { manager.config.weekdays.contains(weekday) }, set: { enabled in
            var days = Set(manager.config.weekdays)
            if enabled { days.insert(weekday) } else { days.remove(weekday) }
            manager.config.weekdays = days.sorted()
        })).fixedSize()
    }
}

@MainActor
struct HSVReportBody: View {
    let report: HSVAnalysisReport
    private var input: HSVAnalysisInput { report.input }
    private var hsv: HSVTableTeam? { input.table.first { OpenLigaIdentity.same($0.name, "Hamburger SV") } }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(report.phase).font(.title3.weight(.semibold))
                Text("\(report.createdAt.formatted(date: .abbreviated, time: .standard)) · \(report.engine)").font(.callout).foregroundStyle(.secondary)
                Text("Saison \(input.season)/\(String(input.season + 1).suffix(2)) · Spieltag \(input.round.map(String.init) ?? "nicht zuordenbar")")
                    .font(.callout)
                if let note = report.note { Text(note).font(.callout).foregroundStyle(.orange) }
            }
            MatchdayHSVOverview(report: report)
            HSVSupplementCards(report: report)
            GroupBox("Berechnete Ausgangslage – unabhängig vom Sprachmodell") {
                VStack(alignment: .leading, spacing: 8) {
                    if let hsv { Text("HSV: Platz \(hsv.rank) · \(hsv.points) Punkte · \(hsv.played) Spiele · Tordifferenz \(hsv.goalDifference)").fontWeight(.semibold) }
                    HSVProjectionTable(rows: [report.baseline])
                    Text("Δ16/17/18 = HSV-Punkte minus Punkte auf dem jeweiligen Tabellenplatz. Negative Zahl bedeutet Rückstand. Punkteränge sind Spannen allein nach Punkten, keine exakten Platzierungsprognosen.")
                        .font(.callout).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
            }
            GroupBox("HSV-Partie und Szenarien") {
                VStack(alignment: .leading, spacing: 9) {
                    if let own = input.ownGame {
                        fixture(own)
                    } else { Text("Keine HSV-Partie im gewählten Spieltagsbestand gefunden.") }
                    if report.scenarios.isEmpty {
                        Text("Keine HSV-Szenarien: Die Partie ist beendet, ihr Status ist offen oder ein eindeutig zukünftiger Termin fehlt.")
                            .font(.callout).foregroundStyle(.secondary)
                    } else {
                        HSVProjectionTable(rows: report.scenarios)
                        Text("Der jeweilige Gegner erhält ebenfalls seine 0/1/3 Punkte. Alle anderen Spiele bleiben unverändert.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let next = input.nextGame {
                        Text("Nächstes eindeutig zukünftiges HSV-Spiel:").font(.caption.weight(.semibold))
                        fixture(next)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
            }
            GroupBox("Konkurrenz – rechnerisch günstige Resultate, keine Tipps oder Wahrscheinlichkeiten") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Optimierung: größter Abstand zu Platz 16, dann 17 und 18, danach Punkterang nach oben. Jede Begegnung wird einzeln gegen dieselbe Ausgangstabelle gerechnet; die Wünsche sind kein gemeinsam optimiertes Gesamtpaket.")
                        .font(.callout).foregroundStyle(.secondary)
                    if report.wishes.isEmpty { Text("Keine eindeutig zukünftigen Konkurrenzspiele für einen isolierten Vergleich verfügbar.") }
                    ForEach(report.wishes) { wish in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(wish.fixture.home) – \(wish.fixture.away)").fontWeight(.semibold)
                            Text(wish.recommendation)
                            Text(HSVRestMath.wishReason(wish)).font(.callout).foregroundStyle(.secondary)
                            if let kickoff = wish.fixture.kickoff {
                                Text(kickoff.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            }
                            DisclosureGroup("Alle drei Punktevarianten") { HSVProjectionTable(rows: wish.variants).padding(.top, 5) }
                                .font(.callout)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
            }
            GroupBox(report.engine.hasPrefix("Ollama") ? "KI-Einordnung – kann Fehler enthalten" : "Regelbasierte Einordnung – keine KI") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(report.narrative).font(.body).lineSpacing(5).frame(maxWidth: 840, alignment: .leading).textSelection(.enabled)
                    Text("Maßgeblich sind die berechneten Daten oben. Keine recherchierten Nachrichten, Verletzungen, Aufstellungen oder bestätigte Live-Uhr angebunden.")
                        .font(.callout).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
            }
            DisclosureGroup("Form und Spieltagsbestand") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("HSV-Form bis zum Abrufzeitpunkt · jüngstes Ergebnis zuerst").font(.caption.weight(.semibold))
                    if input.hsvForm.isEmpty { Text("Keine passenden abgeschlossenen Spiele verfügbar.") }
                    ForEach(Array(input.hsvForm.enumerated()), id: \.offset) { Text($0.element).font(.callout) }
                    if !input.opponentForm.isEmpty {
                        Text("Gegnerform bis zum Abrufzeitpunkt").font(.caption.weight(.semibold))
                        ForEach(Array(input.opponentForm.enumerated()), id: \.offset) { Text($0.element).font(.callout) }
                    }
                    Divider()
                    ForEach(input.fixtures) { fixture($0) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
            }
            DisclosureGroup("Quelltabelle und Datenstand") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(input.table.sorted { $0.rank < $1.rank }) { row in
                        HStack {
                            Text("\(row.rank).").frame(width: 25, alignment: .leading)
                            Text(row.name).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(row.played) Sp.").frame(width: 55)
                            Text("\(row.points) Pkt.").frame(width: 65, alignment: .trailing)
                        }
                        .font(.callout).monospacedDigit().padding(3)
                        .background(OpenLigaIdentity.same(row.name, "Hamburger SV") ? Color.accentColor.opacity(0.15) : Color.clear)
                    }
                    Text("Daten zusammengestellt: \(input.assembledAt.formatted(date: .abbreviated, time: .standard))")
                    Text("Letzter erfasster Spiel-Datenabruf: \(time(input.lastScoreNetwork))")
                    Text("Letzter erfasster Tabellenabruf: \(time(input.lastTableNetwork))")
                    Text("Zusammenstellungszeit und Netzabruf sind nicht die Änderungszeit der Quelle. Es gibt keinen bestätigten Zeitpunkt für einen historischen Tabellenstand.")
                    Link("Daten: OpenLigaDB · ODbL", destination: URL(string: "https://www.openligadb.de/lizenz")!)
                }.font(.callout).foregroundStyle(.secondary).padding(5)
            }
        }
    }
    private func fixture(_ game: HSVFixture) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(game.home) – \(game.away)")
            Text(game.state(now: input.assembledAt)).font(.callout).foregroundStyle(.secondary)
            if let updated = game.sourceUpdate { Text("Quellenmeldung: \(updated)").font(.caption).foregroundStyle(.secondary) }
        }
    }
    private func time(_ date: Date?) -> String { date?.formatted(date: .abbreviated, time: .standard) ?? "nicht erfasst" }
}

@MainActor
struct HSVProjectionTable: View {
    let rows: [HSVProjection]
    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text("Variante").frame(maxWidth: .infinity, alignment: .leading)
                cell("HSV Pkt."); cell("Δ16"); cell("Δ17"); cell("Δ18"); cell("Punkterang")
            }.foregroundStyle(.secondary)
            ForEach(rows) { row in
                HStack {
                    Text(row.label).frame(maxWidth: .infinity, alignment: .leading)
                    cell(String(row.hsvPoints)); cell(String(row.gap16)); cell(String(row.gap17)); cell(String(row.gap18)); cell(row.rankText)
                }
            }
        }.font(.callout).monospacedDigit()
    }
    private func cell(_ text: String) -> some View { Text(text).frame(width: 78, alignment: .trailing) }
}
