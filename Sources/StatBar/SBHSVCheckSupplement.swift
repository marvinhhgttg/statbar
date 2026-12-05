import SwiftUI

@MainActor
struct SBHSVCheckSupplement: View {
    let report: HSVAnalysisReport
    var body: some View {
        SBHSVCheckPanel("4 · Restspieltag & Veränderung", symbol: "arrow.triangle.2.circlepath") {
            if let value = report.supplement {
                comparison(value)
                Divider()
                Text("Gemeinsame Berechnung der offenen Partien").sbFont(16, weight: .semibold)
                Text(value.note).sbFont(14).foregroundStyle(value.rest == nil ? Color.orange : Color.secondary).fixedSize(horizontal: false, vertical: true)
                if let rest = value.rest {
                    Text("\(value.remainingCount) laut Quelle offene Partien · \(rest.count) vollständig geprüfte Kombinationen").sbFont(14)
                    bounds("Restlicher Spieltag", rest)
                    if let today = value.today { bounds("Nur heute terminierte offene Partien (\(value.todayCount))", today) }
                    Label("Jeder Grenzwert wird einzeln bestimmt. Minima und Maxima verschiedener Kennzahlen müssen nicht aus derselben Kombination stammen.", systemImage: "info.circle")
                        .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if !value.conditional.isEmpty {
                        Text("Wenn die HSV-Partie so ausgeht · übrige Restspiele gemeinsam variiert").sbFont(16, weight: .semibold)
                        ForEach(Array(value.conditional.enumerated()), id: \.offset) { pair in bounds(pair.element.label, pair.element.bounds) }
                    }
                    if !value.optimumExample.isEmpty {
                        Divider()
                        Text("Ein gemeinsam günstiges Ergebnispaket").sbFont(16, weight: .semibold).foregroundStyle(Theme.accent)
                        Text("\(value.optimumCount) gleichwertige optimale Pakete. Dieses Beispiel stammt aus der gemeinsamen Berechnung – nicht aus dem Zusammenlegen der Einzelwünsche oben.")
                            .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        ForEach(Array(value.optimumExample.enumerated()), id: \.offset) { pair in
                            ViewThatFits(in: .horizontal) {
                                HStack { Text(pair.element.fixture.home + " – " + pair.element.fixture.away); Spacer(minLength: 10); Text(pair.element.outcome).foregroundStyle(.green).fontWeight(.semibold) }
                                VStack(alignment: .leading, spacing: 4) { Text(pair.element.fixture.home + " – " + pair.element.fixture.away); Text(pair.element.outcome).foregroundStyle(.green).fontWeight(.semibold) }
                            }.sbFont(14).padding(7).background(Color.green.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                        }
                        Text("Ein Rechenbeispiel, keine Prognose. Die Quelltabelle oben bleibt unverändert. Unbekannte zukünftige Tordifferenzen werden nicht vorhergesagt.")
                            .sbFont(14).foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Dieser ältere Bericht enthält keinen gemeinsamen Restspieltag-Vergleich. Es werden keine heutigen Daten nachträglich hineingerechnet.")
                    .sbFont(14).foregroundStyle(.secondary)
            }
        }
    }
    @ViewBuilder private func comparison(_ value: HSVSupplement) -> some View {
        Text("Seit dem vorherigen gespeicherten Check").sbFont(16, weight: .semibold)
        if let item = value.comparison {
            Text(item.previousAt.formatted(date: .abbreviated, time: .standard)).sbFont(14).foregroundStyle(.secondary)
            change("HSV-Punkte", old: item.oldPoints, new: item.newPoints, higherBetter: true)
            change("Tabellenplatz", old: item.oldRank, new: item.newRank, higherBetter: false)
            change("Abstand zu Platz 16", old: item.oldGap16, new: item.newGap16, higherBetter: true)
            change("Punkte auf Platz 16", old: item.oldPlace16Points, new: item.newPlace16Points, higherBetter: false)
            Text("Platz 16 vorher: " + item.oldPlace16Team + " · jetzt: " + item.newPlace16Team).sbFont(14).foregroundStyle(.secondary)
            Text("Vergleich gespeicherter Quellenstände desselben Spieltags. Quellenkorrekturen sind möglich; kein rekonstruierter historischer Live-Verlauf.")
                .sbFont(14).foregroundStyle(.secondary)
        } else {
            Text("Kein früherer passender Vergleichsbericht gespeichert. Ein Freitagsstand wird nicht erfunden.").sbFont(14).foregroundStyle(.secondary)
        }
    }
    private func change(_ title: String, old: Int, new: Int, higherBetter: Bool) -> some View {
        let delta = new-old
        return HStack {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(old) → \(new)").monospacedDigit().frame(width: 100, alignment: .trailing)
            Text(SBHSVCheckLogic.signed(delta)).monospacedDigit().frame(width: 45, alignment: .trailing)
                .foregroundStyle(SBHSVCheckLogic.gapTone(higherBetter ? delta : -delta).color)
        }.sbFont(14)
    }
    private func bounds(_ title: String, _ value: HSVOutcomeBounds) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).sbFont(16, weight: .semibold)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 8) {
                boundCell("HSV-Punkte", SBHSVCheckLogic.span(value.minHSV,value.maxHSV), Theme.accent)
                boundCell("Abstand 16", SBHSVCheckLogic.span(value.min16,value.max16,signed:true), SBHSVCheckLogic.rangeTone(value.min16,value.max16).color)
                boundCell("Abstand 17", SBHSVCheckLogic.span(value.min17,value.max17,signed:true), SBHSVCheckLogic.rangeTone(value.min17,value.max17).color)
                boundCell("Abstand 18", SBHSVCheckLogic.span(value.min18,value.max18,signed:true), SBHSVCheckLogic.rangeTone(value.min18,value.max18).color)
                boundCell("Punkterang", SBHSVCheckLogic.span(value.bestRank,value.worstRank), Theme.accent)
            }
            Text("\(value.count) Kombinationen · Punkterang ohne zukünftige Tordifferenz").sbFont(14).foregroundStyle(.secondary)
        }.padding(10).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
    }
    private func boundCell(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).sbFont(14).foregroundStyle(.secondary)
            Text(value).sbFont(16, weight: .semibold).foregroundStyle(color).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
