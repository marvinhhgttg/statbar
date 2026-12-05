import SwiftUI

@MainActor
struct SBHSVCheckReport: View {
    let report: HSVAnalysisReport
    @ObservedObject private var center = HSVFanCenter.shared
    private var input: HSVAnalysisInput { report.input }
    private var hsv: HSVTableTeam? { input.table.first { OpenLigaIdentity.same($0.name, "Hamburger SV") } }
    var body: some View {
        if center.spoiler {
            Label("Spoilerschutz aktiv", systemImage: "eye.slash").sbFont(18)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                heading
                if SBHSVCheckLogic.consistent(report) {
                    overview
                    ownGame
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            otherGames(scroll: true).frame(minWidth: 540, maxWidth: .infinity)
                            sourceTable.frame(width: 420)
                        }.frame(minWidth: SBHSVCheckLogic.wideMinimumWidth)
                        VStack(alignment: .leading, spacing: 16) { otherGames(scroll: false); sourceTable }
                    }
                    SBHSVCheckSupplement(report: report)
                } else {
                    Label("Gespeicherte Tabelle und Ausgangsberechnung sind nicht konsistent. Keine farbig bewerteten Szenarien daraus angezeigt.", systemImage: "exclamationmark.triangle")
                        .sbFont(16).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                narrative
                form
                sources
            }
        }
    }
    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(report.phase).sbFont(20, weight: .semibold)
            Text("Bericht: " + stamp(report.createdAt) + " · Saison \(input.season)/\(String(input.season+1).suffix(2)) · Spieltag " + (input.round.map(String.init) ?? "nicht zugeordnet"))
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Label("Gespeicherter Datenstand · keine Live-Ansicht", systemImage: "clock")
                .sbFont(14).foregroundStyle(Theme.accent)
            if input.stale { Text("Quelldaten sind im Bericht als veraltet markiert.").sbFont(14).foregroundStyle(.orange) }
            if let note = report.note { Text(note).sbFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private var overview: some View {
        SBHSVCheckPanel("1 · Auf einen Blick", symbol: "chart.bar") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), alignment: .leading)], alignment: .leading, spacing: 10) {
                metric("HSV-Punkte", String(report.baseline.hsvPoints), "aus \(hsv?.played ?? 0) Spielen", Theme.accent)
                metric("Tabellenplatz", hsv.map { String($0.rank) } ?? "—", "gemeldeter Basisplatz", Theme.accent)
                let gap = report.baseline.gap16
                metric("Abstand zu Platz 16", SBHSVCheckLogic.signed(gap), gap > 0 ? "Punkte Vorsprung" : gap < 0 ? "Punkte Rückstand" : "punktgleich", SBHSVCheckLogic.gapTone(gap).color)
                metric("Laut Quelle offen", String(report.supplement?.remainingCount ?? input.fixtures.filter { !$0.finished }.count), "Partien dieses Bestands", .secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), alignment: .leading)], alignment: .leading, spacing: 8) {
                Text("Δ17: " + SBHSVCheckLogic.signed(report.baseline.gap17)).foregroundStyle(SBHSVCheckLogic.gapTone(report.baseline.gap17).color)
                Text("Δ18: " + SBHSVCheckLogic.signed(report.baseline.gap18)).foregroundStyle(SBHSVCheckLogic.gapTone(report.baseline.gap18).color)
                Text("Punkterang: " + report.baseline.rankText).foregroundStyle(.secondary)
            }.sbFont(14).monospacedDigit()
            Text("Ziel dieser Auswertung: zuerst Abstand zu Platz 16, danach zu 17/18 und anschließend Punkterang. Keine Wahrscheinlichkeiten oder Ergebnisprognosen.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func metric(_ title: String, _ value: String, _ hint: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).sbFont(14).foregroundStyle(.secondary)
            Text(value).sbFont(25, weight: .semibold).foregroundStyle(color).monospacedDigit()
            Text(hint).sbFont(14).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
    }
    private var ownGame: some View {
        SBHSVCheckPanel("2 · HSV-Partie · Was ändert ein Sieg, Remis oder eine Niederlage?", symbol: "soccerball") {
            if let game = SBHSVCheckLogic.own(input) {
                fixture(game)
                finishedEffect(game)
                if report.scenarios.isEmpty {
                    Text("Keine Einzelszenarien im Bericht: Partie beendet, Status offen oder kein eindeutig zukünftiger Termin.")
                        .sbFont(14).foregroundStyle(.secondary)
                } else {
                    SBHSVCheckVariants(rows: report.scenarios)
                    Text("Nur diese HSV-Partie verändert sich; auch der Gegner erhält seine Punkte. Alle übrigen Werte bleiben auf der Berichtsbasis.")
                        .sbFont(14).foregroundStyle(.secondary)
                }
            } else { Text("Keine HSV-Partie im Bericht zugeordnet.").sbFont(16).foregroundStyle(.secondary) }
            if let next = input.nextGame, next.id != SBHSVCheckLogic.own(input)?.id, !input.fixtures.contains(where: { $0.id == next.id }) {
                Text("Danach geplant: " + next.home + " – " + next.away + " · " + (next.kickoff.map(stamp) ?? "Termin offen"))
                    .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func otherGames(scroll: Bool) -> some View {
        SBHSVCheckPanel("3 · Weitere Partien (\(SBHSVCheckLogic.others(input).count))", symbol: "list.bullet") {
            Text("Einzelvergleiche, kein gemeinsames Wunschpaket. Die Tabelle rechts bleibt die gespeicherte Basis.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Grün = günstig / gleich gut · Grau = gleichwertig · Rot = Δ16 schlechter · Orange = anderes Kriterium schlechter.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if scroll && !SBHSVCheckLogic.others(input).isEmpty { ScrollView(.vertical, showsIndicators: true) { gameList.padding(.trailing, 5) }.frame(height: 630) }
            else { gameList }
        }
    }
    private var gameList: some View {
        VStack(alignment: .leading, spacing: 10) {
            if SBHSVCheckLogic.others(input).isEmpty { Text("Keine weiteren Partien im gespeicherten Bestand.").sbFont(14).foregroundStyle(.secondary) }
            ForEach(SBHSVCheckLogic.others(input)) { game in
                VStack(alignment: .leading, spacing: 8) {
                    fixture(game)
                    if let wish = report.wishes.first(where: { $0.fixture.id == game.id }) {
                        SBHSVCheckVariants(rows: wish.variants)
                        Text(HSVRestMath.wishReason(wish)).sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else if !game.finished {
                        Text("Keine berechneten Einzelvarianten für diese Partie im Bericht.").sbFont(14).foregroundStyle(.secondary)
                    }
                    finishedEffect(game)
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
            }
        }
    }
    private func fixture(_ game: HSVFixture) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(game.home + " – " + game.away).sbFont(16, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            Text(game.state(now: input.assembledAt)).sbFont(14).foregroundStyle(.secondary)
            if let update = game.sourceUpdate { Text("Quellenmeldung: " + update).sbFont(14).foregroundStyle(.secondary) }
        }
    }
    @ViewBuilder private func finishedEffect(_ game: HSVFixture) -> some View {
        if let item = report.supplement?.finished.first(where: { $0.fixture.id == game.id }) {
            Text(item.pointsText).sbFont(14).foregroundStyle(.secondary)
            if item.newSincePrevious == true { Label("Seit vorherigem Check neu abgeschlossen gemeldet", systemImage: "clock").sbFont(14).foregroundStyle(Theme.accent) }
            if let effect = item.delta16Effect {
                Text("Isolierter Einfluss auf Δ16: " + SBHSVCheckLogic.signed(effect) + " · nicht zu anderen Effekten addieren")
                    .sbFont(14).foregroundStyle(SBHSVCheckLogic.gapTone(effect).color).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private var sourceTable: some View {
        SBHSVCheckPanel("Quelltabelle des Berichts", symbol: "tablecells") {
            Text("Basis: " + stamp(input.assembledAt)).sbFont(14).foregroundStyle(.secondary)
            tableCells("Pl.", "Verein", "Sp.", "TD", "Pkt.").sbFont(14, weight: .semibold).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(input.table.sorted { $0.rank < $1.rank }) { row in
                    tableCells(String(row.rank), row.name, String(row.played), SBHSVCheckLogic.signed(row.goalDifference), String(row.points))
                        .sbFont(14, weight: OpenLigaIdentity.same(row.name,"Hamburger SV") ? .semibold : .regular).monospacedDigit()
                        .padding(.vertical, 5).padding(.horizontal, 4)
                        .background(OpenLigaIdentity.same(row.name,"Hamburger SV") ? Theme.accent.opacity(0.14) : Color.clear)
                        .overlay(alignment: .leading) { if row.rank == 16 { Rectangle().fill(Color.orange).frame(width: 3) } }
                        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 0.5) }
                }
            }
            Text("Blau: HSV · Orange: Vergleichsplatz 16. Diese Tabelle zeigt keine aus Einzelwünschen zusammengesetzte Zukunft.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func tableCells(_ rank: String, _ team: String, _ played: String, _ gd: String, _ points: String) -> some View {
        HStack(spacing: 6) {
            Text(rank).frame(width: 25, alignment: .leading)
            Text(team).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Text(played).frame(width: 28, alignment: .trailing)
            Text(gd).frame(width: 30, alignment: .trailing)
            Text(points).frame(width: 32, alignment: .trailing)
        }
    }
    private var narrative: some View {
        SBHSVCheckPanel(report.engine.hasPrefix("Ollama") ? "5 · Lokale KI-Einordnung · kann Fehler enthalten" : "5 · Regelbasierte Einordnung", symbol: "text.alignleft") {
            Text(report.engine).sbFont(14).foregroundStyle(.secondary)
            Text(report.narrative).sbFont(16).lineSpacing(4).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            Text("Maßgeblich sind die berechneten Werte. Keine angebundenen Nachrichten, Verletzungen, Aufstellungen oder bestätigte Live-Uhr.")
                .sbFont(14).foregroundStyle(.secondary)
        }
    }
    private var form: some View {
        SBHSVCheckPanel("Form · jüngstes gemeldetes Ergebnis zuerst", symbol: "chart.bar") {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 20) { formList("HSV", input.hsvForm).frame(minWidth: 280); formList("Gegner", input.opponentForm).frame(minWidth: 280) }
                VStack(alignment: .leading, spacing: 12) { formList("HSV", input.hsvForm); formList("Gegner", input.opponentForm) }
            }
        }
    }
    private func formList(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).sbFont(16, weight: .semibold)
            if items.isEmpty { Text("Keine passenden abgeschlossenen Spiele gespeichert.").sbFont(14).foregroundStyle(.secondary) }
            ForEach(Array(items.enumerated()), id: \.offset) { Text($0.element).sbFont(14).fixedSize(horizontal: false, vertical: true) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var sources: some View {
        SBHSVCheckPanel("6 · Datenstand & Quellen", symbol: "info.circle") {
            Text("Daten zusammengestellt: " + stamp(input.assembledAt))
            Text("Letzter Spiel-Datenabruf: " + (input.lastScoreNetwork.map(stamp) ?? "nicht erfasst"))
            Text("Letzter Tabellenabruf: " + (input.lastTableNetwork.map(stamp) ?? "nicht erfasst"))
            Text("Zusammenstellung und Netzabruf sind keine Quellen-Änderungszeit. Archivberichte werden nicht mit heutigen Daten vermischt; historische Live-Zwischenstände werden nicht erfunden.")
                .foregroundStyle(.secondary)
            Link("Daten: OpenLigaDB · ODbL 1.0", destination: URL(string: "https://www.openligadb.de/lizenz")!)
        }.sbFont(14)
    }
    private func stamp(_ value: Date) -> String { value.formatted(date: .abbreviated, time: .standard) }
}
@MainActor
struct SBHSVCheckVariants: View {
    let rows: [HSVProjection]
    var body: some View {
        VStack(spacing: 5) {
            cells("Ausgang", "HSV", "Δ16", "Δ17", "Δ18", "Rang").sbFont(14, weight: .semibold).foregroundStyle(.secondary)
            if SBHSVCheckLogic.equalOptions(rows), let row = rows.first {
                Label("Alle \(rows.count) Ausgänge im Punkte-Modell gleichwertig", systemImage: "equal.circle").sbFont(14).foregroundStyle(.secondary)
                Text(rows.map(\.label).joined(separator: " · ")).sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                cells("Gleiche Wirkung", String(row.hsvPoints), SBHSVCheckLogic.signed(row.gap16), SBHSVCheckLogic.signed(row.gap17), SBHSVCheckLogic.signed(row.gap18), row.rankText)
                    .sbFont(14).monospacedDigit().padding(7).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                    let row = pair.element
                    let tone = SBHSVCheckLogic.optionTone(row, among: rows)
                    cells(row.label, String(row.hsvPoints), SBHSVCheckLogic.signed(row.gap16), SBHSVCheckLogic.signed(row.gap17), SBHSVCheckLogic.signed(row.gap18), row.rankText, tone: tone)
                        .sbFont(14).monospacedDigit().padding(7)
                        .background(tone.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(alignment: .leading) { Rectangle().fill(tone.color).frame(width: 3) }
                }
            }
            Text("Farbe: Vergleich mit den anderen Ausgängen derselben Partie, nicht mit einer Siegchance. Δ = HSV-Punkte minus Punkte auf dem jeweiligen Platz. Rang = Punktespanne, keine exakte Platzierungsprognose.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func cells(_ label: String, _ points: String, _ a: String, _ b: String, _ c: String, _ rank: String, tone: SBHSVCheckTone? = nil) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                if let tone { Label(tone.optionCaption, systemImage: tone.symbol).foregroundStyle(tone.color) }
            }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Text(points).frame(width: 32, alignment: .trailing)
            Text(a).frame(width: 34, alignment: .trailing)
            Text(b).frame(width: 34, alignment: .trailing)
            Text(c).frame(width: 34, alignment: .trailing)
            Text(rank).frame(width: 52, alignment: .trailing)
        }
    }
}
