import SwiftUI
import AppKit

@MainActor
final class HSVAnalysisWindow {
    static let shared = HSVAnalysisWindow()
    private var window: NSWindow?
    func show() {
        AppDelegate.dismissTransientInterface()
        HSVAnalysisManager.shared.start()
        if window == nil {
            let hosting = NSHostingController(rootView: HSVAnalysisView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "HSV – Spieltagscheck"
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
            Button("HSV-Spieltagscheck …") { HSVAnalysisWindow.shared.show() }
            if manager.busy { ProgressView().controlSize(.small) }
            else if let report = manager.report { Text(report.createdAt, style: .date).sbFont(16).foregroundStyle(.secondary) }
        }
    }
}

@MainActor
struct HSVAnalysisView: View {
    var body: some View { SBHSVCheckScreen() }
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
            Text(manager.connection).sbFont(16).foregroundStyle(.secondary)
            Text("Nur Loopback-Adressen. Keine Modell-Downloads und keine Änderungen an Ollamas Start-, Server- oder Origins-Einstellungen. Erkannte Cloud-Modelle werden abgewiesen. Das gewählte Modell kann CPU/RAM beanspruchen.")
                .sbFont(16).foregroundStyle(.secondary)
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
                .sbFont(16).foregroundStyle(.secondary)
            Text("Automatik überspringt Wochenenden ohne erkannte Bundesliga-Partie Fr–So. Ollama-Ausfall: klar gekennzeichneter regelbasierter Bericht. Quellenfehler: alten Bericht behalten. Bestehende E-Mail-Automatisierungen bleiben unverändert.")
                .sbFont(16).foregroundStyle(.secondary)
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
    var body: some View { SBHSVCheckReport(report: report) }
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
        }.sbFont(16).monospacedDigit()
    }
    private func cell(_ text: String) -> some View { Text(text).frame(width: 78, alignment: .trailing) }
}
