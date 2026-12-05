import AppKit
import SwiftUI

@MainActor
struct HSVReportMailBar: View {
    let report: HSVAnalysisReport?
    @ObservedObject private var mail = HSVGMService.shared
    @AppStorage("StatBar.HSVFan.Spoiler.v1") private var spoiler = false
    @State private var draft: HSVGMEnvelope?
    @State private var error: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("An mich mailen …") {
                    guard let report, !spoiler else { return }
                    do { draft = try HSVGMEnvelope.make(report) } catch { self.error = error.localizedDescription }
                }.disabled(report == nil || spoiler || mail.busy)
                Spacer()
                if !mail.hasConfig { Button("Gmail-JSON importieren …") { mail.importJSON() }.disabled(mail.busy) }
                else if !mail.connected { Button("Gmail verbinden …") { mail.connect() }.disabled(mail.busy) }
                if mail.busy { ProgressView().controlSize(.small) }
                if mail.authenticating { Button("Anmeldung abbrechen") { mail.cancelLogin() } }
            }
            Text(error ?? mail.status).font(.system(size: 14)).foregroundStyle(.secondary).textSelection(.enabled)
            if spoiler { Text("Mailversand bei aktivem Spoilerschutz gesperrt.").font(.system(size: 14)) }
        }
        .sheet(item: $draft) { HSVReportMailSheet(envelope: $0) }
    }
}
@MainActor
private struct HSVReportMailSheet: View {
    let envelope: HSVGMEnvelope
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var mail = HSVGMService.shared
    @AppStorage("StatBar.HSVFan.Spoiler.v1") private var spoiler = false
    @State private var confirm = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spieltagscheck direkt über Gmail senden").font(.title2.weight(.semibold))
            if spoiler { Text("Spoilerschutz aktiv. Vorschau und Versand gesperrt."); Spacer() }
            else {
                Text("An: \(envelope.recipient)").fontWeight(.semibold)
                Text("Betreff: \(envelope.subject)")
                Text("Vorschau des eingefrorenen Berichts. HTML-Mail mit hellblauer Kurzfassung und Tabellen, vollständigem Textteil und JSON-Datenanhang. Kein erneuter Datenabruf.").font(.system(size: 14)).foregroundStyle(.secondary)
                ScrollView { Text(envelope.plain).font(.system(size: 14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                DisclosureGroup("Datenanhang vor Versand ansehen (JSON)") {
                    ScrollView { Text(String(decoding: envelope.reportJSON, as: UTF8.self)).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 180)
                }.font(.system(size: 14))
                if let pending = mail.pendingAttempt(envelope) {
                    Text("Unbestätigter Versandversuch vom \(pending). Vor erneutem Senden bitte den Gesendet-Ordner in Gmail prüfen.").foregroundStyle(.orange).font(.system(size: 14))
                }
                if let previous = mail.previousSend(envelope) { Text("Dieser Bericht wurde bereits am \(previous) von Gmail zum Versand bestätigt. Erneutes Senden erzeugt eine weitere Mail.").foregroundStyle(.orange).font(.system(size: 14)) }
            }
            Divider()
            HStack {
                Button(mail.hasConfig ? "Client-JSON ersetzen …" : "Client-JSON importieren …") { mail.importJSON() }.disabled(mail.busy)
                Button(mail.connected ? "Gmail neu verbinden …" : "Gmail verbinden …") { mail.connect() }.disabled(!mail.hasConfig || mail.busy)
                if mail.connected { Button("Lokal trennen") { mail.disconnect() }.disabled(mail.busy) }
            }.font(.system(size: 14))
            Text(mail.status).font(.system(size: 14)).textSelection(.enabled)
            if mail.authenticating { Button("Anmeldung abbrechen") { mail.cancelLogin() } }
            HStack {
                if mail.busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Schließen") { dismiss() }.disabled(mail.busy)
                Button("Jetzt senden …") { confirm = true }.disabled(!mail.connected || mail.busy || spoiler)
                    .buttonStyle(.borderedProminent)
            }
        }.font(.system(size: 16)).padding(22).frame(minWidth: 720, idealWidth: 800, minHeight: 600, idealHeight: 750)
        .alert("Diesen Bericht wirklich senden?", isPresented: $confirm) {
            Button("Abbrechen", role: .cancel) {}
            Button("Senden") { mail.send(envelope) }
        } message: { Text("An: \(envelope.recipient)\nBetreff: \(envelope.subject)\n\nVersendet wird exakt der Bericht aus dieser Vorschau. Kein Versand an weitere Empfänger.") }
    }
}
