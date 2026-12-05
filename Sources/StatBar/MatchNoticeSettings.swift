import SwiftUI

@MainActor
struct MatchNoticeSettings: View {
    @AppStorage("StatBarNotifyMatchStarting") private var reminder = true
    @AppStorage("StatBar.Notice.Lead.v2") private var lead = 15
    @AppStorage("StatBar.Notice.ExtraFive.v2") private var extraFive = false
    @AppStorage("StatBar.Notice.PlannedStart.v2") private var plannedStart = false
    @AppStorage("StatBarNotifyGoals") private var scores = true
    @AppStorage("StatBarNotifyFinalScore") private var finals = true
    @AppStorage("StatBar.Notice.Corrections.v2") private var corrections = true
    @AppStorage("StatBar.Notice.Sound.v2") private var sound = true
    @AppStorage("StatBar.Notice.OnlyFollowed.v2") private var onlyFollowed = true
    @AppStorage("StatBar.Notice.IncludePins.v2") private var includePins = true
    @AppStorage("StatBar.Notice.ActivePolling.v2") private var activePolling = true
    @State private var testRequested = false
    private var signature: String { "\(reminder)|\(lead)|\(extraFive)|\(plannedStart)|\(scores)|\(finals)|\(corrections)|\(sound)|\(onlyFollowed)|\(includePins)|\(activePolling)" }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Nur meine Vereine benachrichtigen", isOn: $onlyFollowed)
            Toggle("Auch zusätzlich angeheftete Spiele", isOn: $includePins)
            Text("Ohne gefolgte Vereine oder Pins gibt es bei aktivem Vereinsfilter keine Spielmeldungen.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Toggle("Vor geplantem Anstoß erinnern", isOn: $reminder)
            Picker("Vorlauf", selection: $lead) {
                ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) Minuten").tag($0) }
            }.disabled(!reminder)
            Toggle("Zusätzlich fünf Minuten vorher", isOn: $extraFive).disabled(!reminder || lead == 5)
            Toggle("Hinweis zur geplanten Anstoßzeit – kein bestätigter Beginn", isOn: $plannedStart)
            Text("Die nächsten maximal 40 Erinnerungen innerhalb von sieben Tagen werden lokal vorgemerkt. Bei neu geladenen Terminänderungen werden sie ersetzt. Bei geschlossener App können Termine nicht aktualisiert werden; macOS/Fokus/Ruhezustand können die Anzeige verzögern.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Toggle("Gemeldete Tore und neue Spielstände", isOn: $scores)
            Toggle("Spielstand- und Endstandkorrekturen", isOn: $corrections)
            Toggle("Endergebnisse", isOn: $finals)
            Toggle("Rote und Gelb-Rote Karten – Datenquelle fehlt", isOn: .constant(false)).disabled(true)
            Text("OpenLigaDB liefert in unserer Anbindung keine Kartenereignisse. Karten, tatsächlicher Anstoß und Halbzeit werden nicht aus Uhrzeiten oder per KI erfunden.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Ton für diese Spielmitteilungen", isOn: $sound)
            Toggle("Aktives Abruffenster rund um Spiele", isOn: $activePolling)
            Text("Ab 15 Minuten vor bis maximal drei Stunden nach dem geplanten Anstoß: gewählte Abrufgeschwindigkeit, nie schneller als 60 Sekunden. Das Fenster bestätigt keinen Live-Status. Außerhalb davon und bei Fehlern seltener; keine Garantie für verzögerungsfreie Quelldaten.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Mitteilungsberechtigung anfragen") { NotificationService.shared.requestPermissionIfNeeded() }
                Button("Testmitteilung") { MatchNoticeEngine.shared.testNotification(); testRequested = true }
            }
            if testRequested { Text("Test angefordert. Anzeige hängt von macOS-Berechtigung und Fokus ab.").font(.caption).foregroundStyle(.secondary) }
            Text("Bei abgelehnter Berechtigung: Systemeinstellungen → Mitteilungen → StatBar. Keine erzwungene Umgehung des Fokusmodus. Vorhandene Ein-/Aus-Schalter für Erinnerung, Spielstände und Endergebnisse werden übernommen.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: signature) { _ in MatchNoticeEngine.shared.preferencesChanged() }
    }
}
