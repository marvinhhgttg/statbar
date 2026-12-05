import AppKit
import SwiftUI

@MainActor
final class HSVFanWindow: NSObject, NSWindowDelegate {
    static let shared = HSVFanWindow()
    private var window: NSWindow?
    func show() {
        AppDelegate.dismissTransientInterface()
        if window == nil {
            let host = NSHostingController(rootView: ScrollView { VStack(alignment: .leading, spacing: 18) { SBQuickActions(); HSVFanHomeView() }.padding(20) }.frame(minWidth: 600, minHeight: 500).matchdayScreen())
            let window = NSWindow(contentViewController: host)
            window.title = "StatBar – Meine HSV-Zentrale"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false; window.delegate = self
            window.setContentSize(NSSize(width: 800, height: 850)); window.center(); self.window = window
        }
        HSVFanCenter.shared.start(); HSVFanCenter.shared.beginVisit("window")
        NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification: Notification) { HSVFanCenter.shared.endVisit("window") }
}
@MainActor
struct HSVFanSpoilerShield: ViewModifier {
    @ObservedObject private var center = HSVFanCenter.shared
    func body(content: Content) -> some View {
        Group {
            if center.spoiler {
                VStack(spacing: 18) {
                    Image(systemName: "eye.slash").sbFont(28)
                    Text("Spoilerschutz aktiv").modifier(HSVFanReadableFont(22, weight: .semibold))
                    Text("Ergebnisse, Tabellen und Szenarien bleiben verborgen.").multilineTextAlignment(.center)
                    Button("Zur spoilerfreien HSV-Zentrale") { HSVFanWindow.shared.show() }
                    Button("Spoilerschutz beenden") { center.settings.spoiler = false }
                }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else { content }
        }
    }
}
extension View {
    @MainActor func hsvFanSpoilerShield() -> some View { modifier(HSVFanSpoilerShield()) }
}
@MainActor
struct HSVFanPopupView: View {
    @ObservedObject var controller: PopupController
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Mein HSV").modifier(HSVFanReadableFont(22, weight: .bold)).foregroundStyle(Theme.accent); Spacer()
                    Menu { SBMainMenu() } label: { Image(systemName: "line.3.horizontal") }
                        .menuStyle(.borderlessButton).help("Hauptmenü")
                    Button { controller.openSettings() } label: { Image(systemName: "gearshape") }.help("Einstellungen")
                }
                SBQuickActions()
                HSVFanHomeView(open: { game, league in
                    if let match = HSVFanCenter.shared.match(game, league: league) { controller.openDetail(match) }
                })
            }.sbInterface(notch: controller.isNotchPresentation).padding(16).fixedSize(horizontal: false, vertical: true)
                .background(PopupHeightReporter(extra: PopupVerticalSizing.gripHeight, chrome: false))
        }.frame(maxHeight: controller.popupViewportHeight, alignment: .top)
    }
}
@MainActor
struct HSVFanHomeView: View {
    var open: ((HSVFixture, HSVSimLeague) -> Void)? = nil
    @ObservedObject private var center = HSVFanCenter.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(center.settings.focus.title).modifier(HSVFanReadableFont(18, weight: .semibold)); Spacer()
                if center.loading { ProgressView().controlSize(.small) }
                Button("Aktualisieren") { center.refresh(force: true) }.disabled(center.loading)
            }
            if center.settings.selection == .both {
                Picker("An der Notch festhalten", selection: Binding(get: { center.settings.effectiveLeague }, set: { center.settings.activeLeague = $0 })) {
                    Text("HSV Männer").tag(HSVSimLeague.men); Text("HSV Frauen").tag(HSVSimLeague.women)
                }.pickerStyle(.segmented)
                Text("Kein automatischer Wechsel zwischen Männer- und Frauenpartie.").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
            }
            Toggle("Spiel selbst schauen · Spoilerschutz", isOn: $center.settings.spoiler)
            ForEach(center.settings.selection.leagues) { league in HSVFanLeagueCard(league: league, open: open) }
            HStack {
                Button("Ergebnis freigeben / nächste Partie") { center.releaseResults() }; Spacer()
                Button("Großes HSV-Fenster") { HSVFanWindow.shared.show() }
            }.modifier(HSVFanReadableFont(14))
            Text("Gemeldete Stände sind kein bestätigter Live-Status. Simulationen sind Punkte-Modelle, keine Vorhersagen. Neue Ereignisse und automatische Rückblicke erfordern eine laufende App und erfolgreiche Abrufe.").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
        }
        .modifier(HSVFanReadableFont(16))
        .groupBoxStyle(HSVFanReadableGroupBox())
        .onAppear { center.start() }
    }
}
@MainActor
private struct HSVFanLeagueCard: View {
    let league: HSVSimLeague
    let open: ((HSVFixture, HSVSimLeague) -> Void)?
    @ObservedObject private var center = HSVFanCenter.shared
    @State private var showAll = false
    @State private var competitionExpanded = false
    @Environment(\.sbPopupOpacity) private var surfaceOpacity
    var body: some View {
        GroupBox(league.title + " · " + league.competition) {
            VStack(alignment: .leading, spacing: 16) {
                if center.spoiler {
                    Text("Spoilerschutz: Ergebnisse, Tabellenlage und Rückblicke ausgeblendet.")
                    if let data = center.data[league], let next = data.next(now: Date()) { fixture(next, result: false) }
                    else { Text("Nächster Termin noch nicht verfügbar.").foregroundStyle(.secondary) }
                } else if let data = center.data[league] {
                    if !center.fresh(league) { Text(center.errors[league] ?? "Gespeicherter Stand: älter als drei Minuten, keine aktuelle Fortschreibung.").foregroundStyle(.orange).modifier(HSVFanReadableFont(14)) }
                    Text("Abruf: \(data.at.formatted(date: .abbreviated, time: .standard))\(data.live ? " · vorläufige Live-Basis" : " · abgeschlossene Spiele")").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
                    if let own = data.own {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 10)], spacing: 10) {
                            SBHSVMetric(title: "Tabellenplatz", value: String(own.rank))
                            SBHSVMetric(title: "Punkte", value: String(own.points))
                            SBHSVMetric(title: "Spiele", value: String(own.played))
                        }
                        let boundary = center.settings.boundary(league)
                        if let compare = data.table.first(where: { $0.rank == boundary }) { Text("Δ\(boundary): \(HSVFanMath.signed(own.points - compare.points)) · HSV-Punkte minus Punkte auf Platz \(boundary)") }
                        let target = center.settings.target(league, rank: own.rank)
                        if let above = data.table.first(where: { $0.rank == target }) { Text("Blick nach oben · Platz \(target): \(above.name), \(max(0, above.points - own.points)) Punkte Abstand").modifier(HSVFanReadableFont(16)) }
                    }
                    if let next = data.next(now: Date()) { fixture(next, result: false) }
                    if let active = data.fixtures.first(where: { data.involves($0) && !$0.finished && data.defaults[$0.id] != nil }) { fixture(active, result: true) }
                    DisclosureGroup("Seit deinem letzten Besuch") {
                        Text(center.visitText(data)).modifier(HSVFanReadableFont(14)).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button("Simulator") { SBCommandRouter.perform(.simulation, league: league) }
                        Button("Tabelle") { SBCommandRouter.perform(.tables, league: league) }
                    }
                    if center.settings.focus != .fixed {
                        DisclosureGroup("Konkurrenz-Konferenz", isExpanded: $competitionExpanded) { competition(data) }
                    }
                    review(data)
                } else { Text(center.errors[league] ?? "HSV-Daten werden geladen …").foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 5)
        }
    }
    private func fixture(_ game: HSVFixture, result: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(game.home) – \(game.away)").fontWeight(.semibold)
            Text(OpenLigaIdentity.same(game.home, league.hsvName) ? "Heimspiel" : "Auswärtsspiel").modifier(HSVFanReadableFont(14))
            if result && !center.spoiler { Text("Gemeldeter Stand: \(game.scoreText) · Live-Status unbestätigt") }
            else if let date = game.kickoff {
                Text(date.formatted(date: .complete, time: .shortened)).modifier(HSVFanReadableFont(16))
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let remaining = max(0, Int(date.timeIntervalSince(context.date)))
                    Text(remaining > 0 ? "Geplanter Anstoß in \(remaining / 86400) T \((remaining / 3600) % 24) Std \((remaining / 60) % 60) Min" : "Geplanter Termin erreicht · tatsächlicher Beginn unbestätigt").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
                }
            }
            if !center.spoiler, open != nil { Button("Spieldetail öffnen") { open?(game, league) }.modifier(HSVFanReadableFont(14)) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(Theme.accent.opacity(0.07 * surfaceOpacity), in: RoundedRectangle(cornerRadius: 11))
    }
    @ViewBuilder private func competition(_ data: HSVFanData) -> some View {
        Text("Ziel: \(center.settings.goal(league).title) · Vergleich mit Platz \(center.rank(data))").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
        if center.calculating { ProgressView("Punktevarianten berechnen …").controlSize(.small) }
        if center.fresh(league) {
            let all = center.wishes[league] ?? []
            let today = all.filter { $0.fixture.kickoff.map { HSVSchedule.calendar.isDateInToday($0) } == true }
            Text("Heute: \(today.filter { $0.influence > 0 }.count) offene Partien mit unterschiedlichem Einfluss auf dein Ziel").modifier(HSVFanReadableFont(16))
            Toggle("Auch spätere und gleichwertige Partien dieser Runde", isOn: $showAll).modifier(HSVFanReadableFont(14))
            let shown = showAll ? all : today.filter { $0.influence > 0 }
            if shown.isEmpty { Text("Keine passenden offenen Konkurrenzpartien für diese Ansicht.").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary) }
            ForEach(shown) { wish in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(wish.explanation)
                        Text("Einzelbetrachtung · nicht zu einem gemeinsamen Optimum addieren.").foregroundStyle(.secondary)
                        ForEach(wish.variants) { variant in Text("\(variant.outcome.label): HSV \(variant.metric.points) Pkt. · Δ\(center.rank(data)) \(HSVFanMath.signed(variant.metric.gap)) · Punkterang \(variant.metric.rankText)") }
                        if let outcome = data.defaults[wish.id], let current = wish.variants.first(where: { $0.outcome == outcome }) {
                            Text("Bleibt der gemeldete Ausgang so: Δ\(center.rank(data)) \(HSVFanMath.signed(current.metric.gap)). Live-Status unbestätigt.")
                        }
                    }.modifier(HSVFanReadableFont(14)).padding(.top, 5)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(wish.fixture.home) – \(wish.fixture.away)").modifier(HSVFanReadableFont(16))
                        Text(wish.recommendation).modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
                    }
                }
            }
            DisclosureGroup("Gemeinsamer Spieltagsverlauf · vollständiger 1X2-Vergleich") {
                VStack(alignment: .leading, spacing: 6) {
                    if let result = center.joint[league] {
                        Text("Spieltag \(result.round): \(result.count) Kombinationen, \(result.equivalents) gleichwertige Optima.")
                        Text("Δ\(center.rank(data)) von \(result.lowGap) bis \(result.highGap). Ein günstiges Paket: HSV \(result.best.points) Punkte, Punkterang \(result.best.rankText).")
                        ForEach(data.fixtures.filter { result.choices[$0.id] != nil }) { game in Text("\(game.home) – \(game.away): \(result.choices[game.id]?.label ?? "–")") }
                        Text("Ein gemeinsames Optimum, keine Prognose. Tordifferenz und spätere Runden nicht simuliert.").foregroundStyle(.secondary)
                    } else { Text(center.jointErrors[league] ?? "Noch keine vollständige Berechnung verfügbar.") }
                }.modifier(HSVFanReadableFont(14)).padding(.top, 5)
            }
        } else { Text("Konkurrenzbewertungen pausieren bei veralteten oder fehlgeschlagenen Abrufen.").modifier(HSVFanReadableFont(14)) }
    }
    @ViewBuilder private func review(_ data: HSVFanData) -> some View {
        DisclosureGroup("Was hat uns der Spieltag gebracht?") {
            VStack(alignment: .leading, spacing: 8) {
                if let round = data.currentRound(now: Date()) {
                    Text("Aktuelle Zielrunde").fontWeight(.semibold)
                    Text(center.reviewText(data, round: round)).textSelection(.enabled)
                    Button("Rundenvergleich ab jetzt neu beginnen") { center.captureRound(league) }.disabled(!center.fresh(league))
                    Text("Ersetzt den Vergleich dieser Runde. Bei begonnener Runde ausdrücklich nur Teil-Vergleich.").foregroundStyle(.secondary)
                }
                ForEach(center.history.filter { $0.league == league }.prefix(5)) { report in
                    DisclosureGroup("Gespeichert: Spieltag \(report.round) · \(report.at.formatted(date: .abbreviated, time: .shortened))") { Text(report.text).textSelection(.enabled) }
                }
                Text("Gespeicherte Rückblicke zeigen den damaligen Abruf, keine nachträglich rekonstruierte Tabelle.").foregroundStyle(.secondary)
                if let next = data.next(now: Date()), center.fresh(league) {
                    Text("Nächste HSV-Partie · isolierte Punktevarianten").fontWeight(.semibold)
                    ForEach(HSVSimOutcome.allCases, id: \.rawValue) { outcome in
                        if let metric = try? HSVFanMath.variant(data, fixture: next, outcome: outcome, boundary: center.rank(data)) { Text("\(outcome.label): HSV \(metric.points) Pkt. · Δ\(center.rank(data)) \(HSVFanMath.signed(metric.gap)) · Punkterang \(metric.rankText)") }
                    }
                    Text("Andere offene Spiele unverändert. Für gemeinsame Szenarien den Simulator öffnen.").foregroundStyle(.secondary)
                }
            }.modifier(HSVFanReadableFont(14)).padding(.top, 6)
        }
    }
}
@MainActor
struct HSVFanSettingsView: View {
    @ObservedObject private var center = HSVFanCenter.shared
    private func bind<T>(_ key: WritableKeyPath<HSVFanSettings, T>) -> Binding<T> {
        Binding(get: { center.settings[keyPath: key] }, set: { center.settings[keyPath: key] = $0 })
    }
    var body: some View {
        GroupBox("HSV-Fokussierung · alle Fan-Funktionen") {
            VStack(alignment: .leading, spacing: 16) {
                Toggle("HSV-Zentrale als Startseite und HSV-Fokus verwenden", isOn: bind(\.enabled))
                Picker("Meine Mannschaften", selection: bind(\.selection)) { ForEach(HSVFanSelection.allCases) { Text($0.title).tag($0) } }
                Text("Ausgewählte Wettbewerbe werden aktiviert; andere aktivierte Ligen bleiben erhalten.").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
                Picker("Fokus", selection: bind(\.focus)) { ForEach(HSVFanFocus.allCases) { Text($0.title).tag($0) } }
                Toggle("Freie Konferenz: angeheftete Spiele automatisch wechseln", isOn: bind(\.rotate))
                Stepper("Wechsel alle \(center.settings.rotationSeconds) Sekunden", value: bind(\.rotationSeconds), in: 5...120, step: 5)
                Picker("HSV-Endergebnis stehen lassen", selection: bind(\.retention)) { ForEach(HSVFanRetention.allCases) { Text($0.title).tag($0) } }
                if center.settings.retention == .minutes { Stepper("\(center.settings.retentionMinutes) Minuten ab erster Endstand-Erfassung", value: bind(\.retentionMinutes), in: 5...1440, step: 5) }
                ForEach(HSVSimLeague.allCases) { league in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(league.title + " · eigene Tabellenziele").modifier(HSVFanReadableFont(18, weight: .semibold))
                        Picker("Ziel", selection: bind(league == .men ? \.menGoal : \.womenGoal)) { ForEach(HSVFanGoal.allCases) { Text($0.title).tag($0) } }
                        Stepper("Absicherung: Abstand zu Platz \(center.settings.boundary(league))", value: bind(league == .men ? \.menBoundary : \.womenBoundary), in: 1...league.teamCount)
                        Picker("Blick nach oben", selection: bind(league == .men ? \.menTarget : \.womenTarget)) {
                            Text("Nächster Platz über dem HSV").tag(0)
                            ForEach(1...league.teamCount, id: \.self) { Text("Platz \($0)").tag($0) }
                        }
                    }
                }
                Divider()
                Toggle("Spiel selbst schauen · Ergebnisse und Mitteilungen verbergen", isOn: bind(\.spoiler))
                Toggle("HSV-Anstoß-Erinnerung", isOn: bind(\.reminder))
                Stepper("\(center.settings.reminderMinutes) Minuten vor geplantem Anstoß", value: bind(\.reminderMinutes), in: 5...60, step: 5)
                Toggle("Gemeldete HSV-Ergebnisänderungen", isOn: bind(\.scores))
                Toggle("HSV-Endstände und Endstandkorrekturen", isOn: bind(\.finals))
                Toggle("Abstandsschwelle durch Konkurrenz überschritten", isOn: bind(\.competitionAlerts))
                Stepper("Schwelle: ΔZielplatz = \(center.settings.threshold) Punkte", value: bind(\.threshold), in: -15...15)
                Text("Hinweis beim Wechsel von oberhalb auf/unter die Schwelle oder zurück. Beim ersten Abruf keine nachträgliche Ereignisserie.").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
                Toggle("Neu fertiggestellter Spieltagsrückblick", isOn: bind(\.reviewAlerts))
                Toggle("Mitteilungston", isOn: bind(\.sound))
                HStack {
                    Button("Mitteilungsberechtigung prüfen") { NotificationService.shared.requestPermissionIfNeeded() }
                    Button("HSV-Zentrale öffnen") { HSVFanWindow.shared.show() }
                }
                Text("Spoilerschutz blendet bestehende Tabellen-, Konferenz-, Analyse- und Simulatorfenster aus. Erinnerungen enthalten nur den Termin. Zugestellte Mitteilungen werden beim Aktivieren entfernt.").modifier(HSVFanReadableFont(14)).foregroundStyle(.secondary)
            }.padding(.top, 6)
        }
    }
}

// StatBar HSV readable typography v1
private struct HSVFanReadableFont: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 16
    private let weight: Font.Weight
    init(_ size: CGFloat, weight: Font.Weight = .regular) {
        self._size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
    }
    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}
private struct HSVFanReadableGroupBox: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        GroupBox {
            configuration.content
        } label: {
            configuration.label.modifier(HSVFanReadableFont(17, weight: .semibold))
        }
        .groupBoxStyle(MatchdayGroupBoxStyle())
    }
}
