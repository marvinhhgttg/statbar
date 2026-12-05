import Foundation
import SwiftUI
import WidgetKit

struct SBWTableWidget: Widget {
    private var tableFamilies: [WidgetFamily] {
        if #available(macOS 27.0, *) {
            return [.systemSmall, .systemMedium, .systemLarge, .systemExtraLargePortrait]
        }
        return [.systemSmall, .systemMedium, .systemLarge]
    }
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "StatBar.Mac.Table.v1", intent: SBWTableIntent.self, provider: SBWTableProvider()) { SBWTableView(entry: $0) }
            .configurationDisplayName("StatBar · Tabelle")
            .description("Wählbare Liga und Saison. Vorläufige Live-Projektion nur bei konsistenter Datenbasis.")
            .supportedFamilies(tableFamilies)
    }
}
struct SBWMatchWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "StatBar.Mac.Match.v1", intent: SBWMatchIntent.self, provider: SBWMatchProvider()) { SBWMatchView(entry: $0) }
            .configurationDisplayName("StatBar · Gewählte Partie")
            .description("Ein dauerhaft gewähltes Spiel. Keine erfundene Live-Minute und kein automatischer Austausch der Partie.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
struct SBWDayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "StatBar.Mac.Today.v1", intent: SBWDayIntent.self, provider: SBWDayProvider()) { SBWDayView(entry: $0) }
            .configurationDisplayName("StatBar · Heute")
            .description("Heutige Spielpaarungen in allen fünf angebundenen Wettbewerben oder einem gewählten Wettbewerb.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
@main
struct StatBarMacWidgets: WidgetBundle {
    var body: some Widget {
        SBWHSVWidget()
        SBWTableWidget(); SBWMatchWidget(); SBWDayWidget(); SBWDiagnosticWidget()
    }
}


// BEGIN STATBAR STATIC DIAGNOSTIC V1
struct SBWDiagnosticEntry: TimelineEntry, Sendable {
    let date: Date
    let state: String
}

struct SBWDiagnosticProvider: TimelineProvider {
    func placeholder(in context: Context) -> SBWDiagnosticEntry {
        SBWDiagnosticEntry(date: Date(), state: "PLATZHALTER")
    }
    func getSnapshot(in context: Context,
                     completion: @escaping @Sendable (SBWDiagnosticEntry) -> Void) {
        completion(SBWDiagnosticEntry(date: Date(), state: "SNAPSHOT OK"))
    }
    func getTimeline(in context: Context,
                     completion: @escaping @Sendable (Timeline<SBWDiagnosticEntry>) -> Void) {
        let entry = SBWDiagnosticEntry(date: Date(), state: "TIMELINE OK")
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct SBWDiagnosticWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StatBar.Mac.Diagnostic.v1",
                            provider: SBWDiagnosticProvider()) { entry in
            VStack(alignment: .leading, spacing: 10) {
                Text("StatBar · Diagnosetest").font(.headline)
                Text(entry.state).font(.system(.title3, design: .monospaced)).bold()
                Text("Ohne AppIntents und Netzwerk.").font(.caption)
                Text(entry.date, style: .time).font(.caption2)
            }
            .containerBackground(.background, for: .widget)
            .unredacted()
        }
        .configurationDisplayName("StatBar · Diagnosetest")
        .description("Isolierter Timeline-Test. Keine Sportdaten und keine Konfiguration.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
// END STATBAR STATIC DIAGNOSTIC V1


// StatBar HSV portrait widget v1. Refresh cadence remains controlled by macOS.
struct SBWHSVEntry: TimelineEntry, Sendable {
    var date: Date
    var input: SBWHSVInput? = nil
    var hidden = true
    var warning: String? = nil
    var stale = false
}
struct SBWHSVProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SBWHSVEntry { SBWHSVEntry(date: Date(),warning: "HSV · Spieltagscheck") }
    func snapshot(for configuration: SBWHSVIntent, in context: Context) async -> SBWHSVEntry {
        if context.isPreview { return placeholder(in: context) }
        return await entry(configuration)
    }
    func timeline(for configuration: SBWHSVIntent, in context: Context) async -> Timeline<SBWHSVEntry> {
        let value = await entry(configuration)
        var entries = [value]
        if let input = value.input, !value.stale {
            var old = value; old.date = max(value.date.addingTimeInterval(1),input.fetchedAt.addingTimeInterval(301))
            old.stale = true; old.warning = "Stand veraltet · Bewertung pausiert"
            entries.append(old)
        }
        return Timeline(entries: entries,policy: .after(Date().addingTimeInterval(5*60)))
    }
    private func entry(_ configuration: SBWHSVIntent) async -> SBWHSVEntry {
        var value = SBWHSVEntry(date: Date())
        guard !configuration.hideScores else { value.warning = "Spoilerschutz · Widget bearbeiten"; return value }
        let store = SBWHSVStore()
        guard let policy = store.policy() else { value.warning = "StatBar einmal öffnen · gemeinsame Daten freigeben"; return value }
        guard policy.allowed else { value.warning = policy.spoiler ? "Spoilerschutz der App aktiv" : "HSV-/Bundesliga-Abruf pausiert"; return value }
        value.hidden = false
        if let cached = store.input(), cached.season == SBWMath.season(), cached.fresh(Date()) { value.input = cached; return value }
        do {
            var input = try await SBWClient.shared.hsvInput()
            guard let currentPolicy = store.policy(), currentPolicy.allowed else { value.hidden = true; return value }
            input.goal = currentPolicy.effectiveGoal; input.boundary = currentPolicy.effectiveBoundary
            guard store.policy()?.allowed == true else { value.hidden = true; value.warning = "Spoilerschutz oder Abrufpause aktiv"; return value }
            try store.setInput(input)
            value.input = input
        } catch {
            if let old = store.input(), old.season == SBWMath.season() { value.input = old }
            value.stale = true; value.warning = "Kein frischer Abruf · Bewertung pausiert"
        }
        value.date = Date()
        return value
    }
}
struct SBWHSVWidget: Widget {
    private var hsvFamilies: [WidgetFamily] {
        if #available(macOS 27.0, *) { return [.systemLarge, .systemExtraLargePortrait] }
        return [.systemLarge]
    }
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: SBWHSVStore.kind,intent: SBWHSVIntent.self,provider: SBWHSVProvider()) { SBWHSVGalleryView(entry: $0) }
            .configurationDisplayName("StatBar · HSV-Spieltagscheck")
            .description("Alle neun Partien hochkant und knapp. Gemeldete Stände und HSV-Bewertung; Aktualisierung durch macOS.")
            .supportedFamilies(hsvFamilies)
    }
}
struct SBWHSVView: View {
    let entry: SBWHSVEntry
    private var allowed: Bool { !entry.hidden && SBWHSVStore().policy()?.allowed == true }
    private var fresh: Bool { !entry.stale && entry.input?.fresh(max(Date(),entry.date)) == true }
    var body: some View {
        VStack(alignment: .leading,spacing: 5) {
            Text("HSV · Spieltagscheck").font(.system(size: 16,weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            if !allowed {
                Spacer()
                Label(entry.warning ?? "Spoilerschutz aktiv",systemImage: "eye.slash").font(.caption)
                Text("Freigabe in App und Widget erforderlich.").font(.caption2).foregroundStyle(.secondary)
                Spacer()
            } else if let input = entry.input {
                if let metric = try? SBWHSVMath.summary(input) {
                    Text("\(metric.points) Pkt. · Δ\(metric.boundary) \(signed(metric.gap)) · Rang \(metric.rank)")
                        .font(.system(size: 12,weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                }
                Text(verbatim: "\(input.round). Spieltag · \(input.season)/\(input.season+1) · \(input.effectiveGoal == "climb" ? "Nach oben" : "Absichern")")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                Divider()
                ForEach(SBWHSVMath.ordered(input)) { game in
                    Link(destination: SBWLinks.make("hsvcheck",league: .bundesliga,season: input.season,matchID: game.id)!) {
                        row(game,input: input)
                    }.buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                if let warning = entry.warning { Text(warning).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(2) }
                HStack(spacing: 3) {
                    Text(fresh ? "Stand" : "Gespeichert")
                    Text(input.fetchedAt,style: .time)
                }.font(.system(size: 9)).foregroundStyle(.secondary)
                Text("OpenLigaDB · ODbL 1.0 · kein Live-Takt garantiert")
                    .font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Spacer()
                Text(entry.warning ?? "Noch keine Spieltagsdaten").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .widgetURL(SBWLinks.make("hsvcheck",league: .bundesliga,season: entry.input?.season ?? SBWMath.season()))
        .containerBackground(for: .widget) { Color.clear }
    }
    private func row(_ game: SBWHSVFixture,input: SBWHSVInput) -> some View {
        let result = fresh ? (try? SBWHSVMath.evaluate(input,game: game,now: max(Date(),entry.date))) : nil
        let tone = result?.tone
        let color: Color = tone.map { value in
            switch value { case .good: return .green; case .bad: return .red; case .secondary: return .orange; case .equal: return .secondary }
        } ?? (game.hsv ? .accentColor : .secondary)
        let status: String = game.finished ? (game.score == nil ? "Endstand fehlt" : "Endstand") : (game.included != nil ? "Wenn es so bleibt" : (game.kickoff.map { $0 > input.at ? $0.formatted(date: .omitted,time: .shortened) : "Status offen" } ?? "Termin offen"))
        return VStack(alignment: .leading,spacing: 2) {
            HStack(spacing: 4) {
                Text(short(game.home)+" – "+short(game.away)).font(.system(size: 11,weight: game.hsv ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 1)
                Text(game.score ?? "–:–").font(.system(size: 13,weight: .bold)).monospacedDigit()
            }
            HStack(spacing: 4) {
                Text(status).foregroundStyle(.secondary)
                Spacer(minLength: 1)
                Text(result?.compactExplanation ?? (fresh ? "Nicht bewertet" : "Veraltet"))
                    .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            }.font(.system(size: 9))
        }.padding(.leading,5).padding(.vertical,4)
            .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 2) }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(game.home+" gegen "+game.away+", "+(game.score ?? "kein gemeldeter Stand")+", "+status+", "+(result?.explanation ?? "keine aktuelle Bewertung"))
    }
    private func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : String(value) }
    private func short(_ name: String) -> String {
        let key = SBWHSVMath.canonical(name)
        let names = ["hamburgersv":"HSV","fcbayernmünchen":"Bayern","fcbayernmunchen":"Bayern","borussiamönchengladbach":"Gladbach","borussiamonchengladbach":"Gladbach","1fcunionberlin":"Union","rbleipzig":"Leipzig","1fsvmainz05":"Mainz","bayer04leverkusen":"Leverkusen","scfreiburg":"Freiburg","tsghoffenheim":"Hoffenheim","fcaugsburg":"Augsburg","1fcköln":"Köln","1fckoln":"Köln","eintrachtfrankfurt":"Frankfurt","svwerderbremen":"Bremen","fcschalke04":"Schalke","borussiadortmund":"Dortmund","sv07elversberg":"Elversberg","vfbstuttgart":"Stuttgart","scpaderborn07":"Paderborn"]
        return names[key] ?? name
    }
}


// Build 12: standard-size gallery entry; the full check remains portrait.
struct SBWHSVGalleryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SBWHSVEntry
    var body: some View {
        Group {
            if family == .systemLarge { introduction }
            else { SBWHSVView(entry: entry) }
        }
    }
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HSV · Spieltagscheck").font(.headline)
            Text("Hochformat verfügbar").font(.title3)
            Text("Für alle neun Partien: Rechtsklick auf das Widget und die extra-große Hochformatgröße wählen.")
                .font(.caption).foregroundStyle(.secondary)
            if entry.hidden || SBWHSVStore().policy()?.allowed != true {
                Label("Spoilerschutz / Freigabe prüfen", systemImage: "eye.slash").font(.caption)
            } else if let input = entry.input {
                Text(verbatim: "\(input.round). Spieltag · \(input.season)/\(input.season + 1)").font(.caption)
                Text("Datenstand").font(.caption2).foregroundStyle(.secondary)
                Text(input.fetchedAt, style: .time).font(.caption).monospacedDigit()
            }
            Spacer(minLength: 0)
            Text("Ergebnisse bei Bedarf in App und Widget freigeben.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .widgetURL(SBWLinks.make("hsvcheck", league: .bundesliga, season: entry.input?.season ?? SBWMath.season()))
        .containerBackground(for: .widget) { Color.clear }
    }
}
