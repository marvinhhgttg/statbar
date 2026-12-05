import SwiftUI

@MainActor
struct HSVSupplementCards: View {
    let report: HSVAnalysisReport
    var body: some View {
        if let supplement = report.supplement {
            VStack(alignment: .leading, spacing: 16) {
                GroupBox("Fazit zuerst") {
                    Text(HSVRestMath.summary(input: report.input, supplement: supplement)).font(.body).lineSpacing(5).frame(maxWidth: 840, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled).padding(8)
                }
                comparison(supplement)
                if !supplement.finished.isEmpty { finished(supplement) }
                GroupBox("Was ist im restlichen Spieltag noch möglich?") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(supplement.note).font(.callout).foregroundStyle(.secondary)
                        if let bounds = supplement.rest {
                            Text("\(supplement.remainingCount) laut Quelle offene Partien · \(bounds.count) vollständig geprüfte 1/X/2-Kombinationen")
                                .font(.caption.weight(.semibold))
                            HSVBoundsRow(title: "Restlicher Spieltag", bounds: bounds)
                            if let today = supplement.today {
                                HSVBoundsRow(title: "Nur heutige offene Partien (\(supplement.todayCount))", bounds: today)
                            }
                            Text("Positiver Abstand = Vorsprung, negativer Abstand = Rückstand. Jeder Min-/Max-Wert wird für sich über alle Varianten bestimmt; die einzelnen Grenzwerte müssen nicht aus derselben Kombination stammen. Punkterang ohne künftige Tordifferenzen.")
                                .font(.callout).foregroundStyle(.secondary)
                            if !supplement.conditional.isEmpty {
                                Divider()
                                Text("Eigener Ausgang und alle übrigen Restspiele gemeinsam").font(.caption.weight(.semibold))
                                ForEach(supplement.conditional) { item in
                                    HSVBoundsRow(title: item.label, bounds: item.bounds)
                                }
                            }
                            if !supplement.optimumExample.isEmpty {
                                DisclosureGroup("Ein gemeinsam günstiges Ergebnispaket") {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text("Optimiert zuerst Δ16, dann Δ17/18 und danach den Punkterang nach oben. \(supplement.optimumCount) gleichwertige optimale Kombination(en); dies ist nur ein Beispiel, keine Prognose.")
                                            .font(.callout).foregroundStyle(.secondary)
                                        ForEach(supplement.optimumExample) { row in
                                            HStack {
                                                Text("\(row.fixture.home) – \(row.fixture.away)")
                                                Spacer()
                                                Text(row.outcome).fontWeight(.semibold)
                                            }.font(.callout)
                                        }
                                    }.padding(.top, 6)
                                }
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
            }
        } else {
            GroupBox("Erweiterter Spieltagscheck") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Dieser ältere Bericht enthält noch keinen gemeinsamen Restspieltag-Vergleich. Er wird nicht nachträglich mit heutigen Daten vermischt.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Neue Analyse mit erweitertem Bericht") { HSVAnalysisManager.shared.request() }
                        .disabled(HSVAnalysisManager.shared.busy)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
        }
    }
    private func comparison(_ supplement: HSVSupplement) -> some View {
        GroupBox("Was hat sich seit dem vorherigen Check verändert?") {
            VStack(alignment: .leading, spacing: 7) {
                if let value = supplement.comparison {
                    Text("Vergleichs-Datenstand: \(value.previousAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.callout).foregroundStyle(.secondary)
                    comparisonRow("HSV-Punkte", old: value.oldPoints, new: value.newPoints, higherBetter: true)
                    comparisonRow("HSV-Tabellenplatz", old: value.oldRank, new: value.newRank, higherBetter: false)
                    comparisonRow("Punkte auf Platz 16", old: value.oldPlace16Points, new: value.newPlace16Points, higherBetter: false)
                    comparisonRow("Abstand zu Platz 16", old: value.oldGap16, new: value.newGap16, higherBetter: true)
                    Text("Platz 16 vorher: \(value.oldPlace16Team) · jetzt: \(value.newPlace16Team)")
                        .font(.callout).foregroundStyle(.secondary)
                    Text("Vergleich zweier gespeicherter Quellenstände desselben Spieltags, keine rekonstruierte historische Live-Tabelle. Auch Quellenkorrekturen können Änderungen erklären.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Kein früherer passender Vergleichsstand für diesen Spieltag gespeichert. Ein Freitagsstand wird nicht erfunden.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
        }
    }
    private func comparisonRow(_ title: String, old: Int, new: Int, higherBetter: Bool) -> some View {
        let delta = new - old
        let favorable = higherBetter ? delta > 0 : delta < 0
        return HStack {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(old) → \(new)").monospacedDigit().frame(width: 110, alignment: .trailing)
            Text(delta > 0 ? "+\(delta)" : String(delta)).monospacedDigit().frame(width: 55, alignment: .trailing)
                .foregroundStyle(delta == 0 ? Color.secondary : (favorable ? Color.green : Color.red))
        }.font(.callout)
    }
    private func finished(_ supplement: HSVSupplement) -> some View {
        GroupBox("Das ist bisher passiert") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(supplement.finished) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("\(item.fixture.home) \(item.fixture.scoreText) \(item.fixture.away)")
                                .fontWeight(item.fixture.involvesHSV ? .bold : .semibold)
                            Spacer()
                            if item.newSincePrevious == true { Text("Neu seit letztem Check").font(.caption).foregroundStyle(Color.accentColor) }
                        }
                        Text(item.pointsText).font(.callout).foregroundStyle(.secondary)
                        if let effect = item.delta16Effect {
                            Text("Isolierter Effekt auf Δ16 im aktuellen Tabellenumfeld: \(effect > 0 ? "+" : "")\(effect)")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .padding(7)
                    .background(item.fixture.involvesHSV ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                }
                Text("Der isolierte Effekt vergleicht die jetzige Punktetabelle mit einer Tabelle ohne nur die Punkte dieser einen Partie. Er ist kein chronologischer Zwischenstand und die Effekte dürfen nicht einfach addiert werden.")
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
        }
    }
}

struct HSVBoundsRow: View {
    let title: String
    let bounds: HSVOutcomeBounds
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold))
            HStack {
                Text("Δ16: \(range(bounds.min16, bounds.max16))")
                Spacer()
                Text("Δ17: \(range(bounds.min17, bounds.max17))")
                Spacer()
                Text("Δ18: \(range(bounds.min18, bounds.max18))")
                Spacer()
                Text("Punkterang: \(range(bounds.bestRank, bounds.worstRank))")
            }.font(.callout).monospacedDigit()
            if bounds.min16 == bounds.max16 { Text("Δ16 ist in allen berücksichtigten Varianten rechnerisch konstant.").font(.caption).foregroundStyle(.secondary) }
        }.padding(7).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
    }
    private func range(_ a: Int, _ b: Int) -> String { a == b ? String(a) : "\(a) bis \(b)" }
}
