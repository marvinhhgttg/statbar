# StatBar Simulator – vorläufige Live-Basis v2

## Voraussetzungen und Reihenfolge
Gesamtausbau v2, Simulator-Grundpatch und Simulator-Abgleich-Korrektur müssen vorhanden sein. Dieser Patch ersetzt nur die Simulator-eigenen Modelle, Engine, Sitzung und Oberfläche sowie die eine Simulator-Lademethode im Provider. Die Ergebnisfortschreibungsprüfung bleibt als optionale, ausdrücklich bestätigte Alternative erhalten. Vorherige Patches nicht erneut ausführen.

## Neue Standardbedienung
- Basis: Vorläufige Livetabelle. Alternative: Nur abgeschlossene Spiele.
- Gemeldete, zeitlich zuordenbare Zwischenstände sind als Bleibt-so-Annahme vorausgewählt.
- Bereits in der Quellentabelle enthaltene Beiträge werden nicht doppelt addiert.
- Offene Spielausgänge ändern ersetzt den bisherigen Beitrag. Keine zweite Vergabe von Spielanzahl/Punkten.
- Spiele ohne gemeldeten Zwischenstand bleiben ohne automatische 0:0-Annahme.
- Der nächste Spieltag wird nach vollständigen offenen Annahmen gemeinsam optimal vorbelegt.
- Eigene Zielspiel-Änderungen setzen Fix. Rest optimal respektiert Fixierungen.
- Neue Basis übernehmen erhält eigene Ausgänge nur für weiterhin offene/relevante Spiele. Endstände ersetzen erledigte Annahmen; ein inzwischen begonnenes altes Zielspiel kann mit seiner Fixierung zu den Zusatzannahmen wechseln.
- Automatische Live-Vorbelegungen folgen beim Übernehmen der neuen Meldung. Manuell geänderte offene Ausgänge bleiben dagegen erhalten.
- Gemeldeten Stand löst die manuelle Annahme der betreffenden laufenden Partie und stellt den im Snapshot gemeldeten Ausgang wieder her.
- Daten bleiben eingefroren. Bei sichtbarem, nicht minimiertem Simulatorfenster prüft die App ungefähr alle 60 Sekunden auf neue Daten. Sie ersetzt die Basis nicht automatisch.
- Schließen stoppt laufende Rechnung/Prüfung. Bis zum Beenden der App bleiben bestehende Eingaben im Speicher.

## Datenprüfung
Frischer Saisonabruf plus frischer Abruf der zeitnahen Runden, danach Tabelle. Vereinszuordnung über Team-IDs. Abweichungen werden nur akzeptiert, wenn sie sich anhand von Endständen bzw. eindeutig zugeordneten gemeldeten Zwischenständen erklären lassen. Je Partie müssen beide Vereine denselben Einrechnungsstand haben. Punkteabweichungen nach unten gegenüber der passenden Ergebnisbilanz werden als Quellwert beibehalten, nicht zurückaddiert; ihre administrative Ursache wird nicht behauptet.

Zeitfenster für unbestätigte Zwischenstände: bis 150 Minuten nach geplantem Anstoß, wie in der vorhandenen vorläufigen Tabelle. Das bestätigt nicht den tatsächlichen Laufend-Status. Fehlende, alte oder widersprüchliche Meldungen werden nicht als gesicherte Live-Daten ausgegeben.

## Rechenbasis
Die sichtbare Vergleichsbasis kann live-inclusive sein. Der Rechenkern startet intern von ihrem ausschließlich abgeschlossenen Anteil und trägt alle offenen Annahmen genau einmal ein. Damit sind Wechsel Sieg > Remis > Niederlage ohne doppelte Punkte oder doppelte Spiele möglich. Netto-Punktänderungen werden relativ zur angezeigten Basis ausgewiesen und können negativ sein.

Zukünftige Tordifferenzen werden nicht erfunden. Die simulierte Tabelle zeigt Punkterang-Spannen. Echte Tabelle, gespeicherte Analysen und sonstige App-Einstellungen werden nicht verändert.

## Prüfstand
25 neue Swift-Regressionsmethoden ergänzt. Bestehende Simulator- und Abgleich-Tests bleiben erhalten. Native Swift-Tests, macOS-Release-Build und Bedienung hier nicht ausgeführt. Installer/Sicherung/Rücknahme, Struktur und unabhängige Referenzfälle werden separat geprüft.

## Abnahme auf macOS
- [ ] swift test und Release-Build erfolgreich; neue Build-Kennung sichtbar.
- [ ] Simulator startet standardmäßig mit Vorläufige Livetabelle.
- [ ] Laufende Führung aus Tabelle bereits enthalten: keine zweiten drei Punkte, keine zweite Partie.
- [ ] Führung zu Remis ändern: Führungsteam minus zwei, Gegenseite plus eins gegenüber dem bisherigen Beitrag.
- [ ] Auch Auswärtssieg/Remis/rückläufiger Zwischenstand plausibel.
- [ ] Nicht gemeldeter Spielstand bleibt ohne automatische 0:0-Annahme.
- [ ] Nur abgeschlossene Spiele funktioniert mit bereinigter Basis, offene Spiele manuell wählbar.
- [ ] Neue Meldung bietet Übernehmen an, überschreibt Auswahl nicht automatisch.
- [ ] Eigene Ziel-Fixierung und manuell veränderter laufender Ausgang bleiben nach Übernehmen erhalten.
- [ ] Eine als beendet gemeldete Partie entfernt ihre bisherige Annahme und zählt tatsächlichen Endstand genau einmal.
- [ ] Früheres Zielspiel wird bei Rundenwechsel gegebenenfalls zur offenen Annahme mit erhaltener Fixierung.
- [ ] Neue Abrufzeit ohne inhaltliche Änderung erzeugt kein neues-Basis-Banner.
- [ ] Fenster schließen/minimieren: keine neuen periodischen Prüfungen im geschlossenen/minimierten Fenster.
- [ ] Offline/Quellenkonflikt lässt den vorhandenen eingefrorenen Stand stehen und kennzeichnet fehlende Aktualitätsbestätigung.
