# StatBar – Simulator-Umschalter HSV Männer / HSV Frauen

## Grundlage
Auf den hochgeladenen Quellstand StatBar-Simulation-Aktueller-Quellstand.txt abgestimmt. Enthält den bisherigen Live-Basis-v2-Simulator und die vorhandene Frauen-Bundesliga-Anbindung. Nur diesen Zusatzpatch anwenden, vorherige Patches nicht wiederholen.

## Funktionen
- Umschalter HSV Männer / HSV Frauen oben im selben Simulatorfenster.
- Zwei getrennte Sitzungen: eigene Datenbasis, Spielausgänge, offene Annahmen, Fixierungen, Live-/Abgeschlossen-Modus und Aktualisierungshinweise je Liga.
- Wechsel stoppt laufende Berechnungen und Prüfungen der verlassenen Sitzung. Nur die aktive sichtbare Sitzung prüft periodisch neue Daten.
- Beim Zurückwechseln werden dieselben Sitzungsobjekte weiterverwendet. Schließen/erneutes Öffnen des Fensters bewahrt sie ebenfalls innerhalb desselben App-Laufs. Keine Speicherung der Szenarien über das vollständige Beenden der App hinaus zugesagt.
- Männer: 18 Vereine, 9 Zielspiele, bis 34 Spiele/Verein; Optimierung zuerst nach Delta16, dann Delta17/18 und Punkterang.
- Frauen: 14 Vereine, 7 Zielspiele, bis 26 Spiele/Verein; Optimierung zuerst nach Delta13, dann Delta14 und Punkterang.
- Frauen-Quelle ffb1, Männer-Quelle bl1. Frauenvereine werden mit der bestehenden Namensnormalisierung verarbeitet. Männer- und Frauendaten werden nicht anhand der bloßen Tabellenlänge erraten.
- Snapshot-Signaturen enthalten die Liga. Eine Sitzung lehnt die Basis der anderen Liga ausdrücklich ab.
- Die bisherige Live-Bereinigung, der Schutz gegen doppelte Beiträge und die bestätigungspflichtige Ergebnisfortschreibung bleiben erhalten und werden anhand der gewählten Ligaregeln geprüft.
- Gemeinsame Menüeinträge heißen wieder HSV-Spieltags-Simulation bzw. Simulation.

## Regelgrundlage und Grenzen
DFB-FAQ zur Saison 2026/27 vom 21.08.2026: 26 Spieltage; die zwei letztplatzierten Frauen-Teams steigen ab. Bei 14 Vereinen sind das Platz 13 und 14. Ein Delta von null beweist keinen sicheren Klassenerhalt. Punktgleiche Teams bekommen weiterhin Punkterangspannen.

Keine erfundenen zukünftigen Tore: Die Auswahl Heimsieg/Remis/Auswärtssieg reicht nicht für eine zukünftige Tordifferenz oder eine exakte Tiebreak-Platzierung. Der Simulator nutzt deshalb Punkte und Rangspannen. Er simuliert weiterhin die nächste vollständig zukünftige, anhand der Quelldaten zuordenbare Runde; es wurde kein zusätzlicher freier Spieltag-Picker ergänzt.

Die separate Männer-KI-/Spieltagsanalyse und deren gespeicherte Berichte bleiben unverändert. Neue Simulationsprojektionen haben einen eigenen Typ und geben für Frauen kein künstliches Delta16 aus.

## Prüfstand
- 58 neue Swift-Tests beigefügt: 33 zu Ligaregeln/Planung/Optimierung/Sitzungsidentität und 25 für die Frauen-Live-Basis (aus den vorhandenen Männer-Regressionen abgeleitet).
- Lokal: Swift-Klammer-/Stringstruktur, Quellreferenzen, Installer, Sicherung, Wiederherstellung und Änderungswächter geprüft.
- Python-Referenzabgleich: kombinatorische Suche gegen unabhängige vollständige Aufzählung für 2187 Frauen- und 19683 Männer-Kombinationen sowie fixierte Fälle mit drei/einem Ergebnis.
- KEIN nativer Swift-Testlauf oder macOS-Build hier: In der Umgebung ist kein Swift-Compiler installiert. Die Python-Prüfung führt nicht den Swift-Code aus und ersetzt keine Typprüfung.
- Frauen-Live-API und tatsächliches macOS-UI-Verhalten nicht abgenommen. Daten fehlen/abweichen dürfen keine Männer-Ersatztabelle in die Frauensitzung laden.

## Anwenden
1. TXT-Patch in Downloads speichern.
2. python3 "$HOME/Downloads/StatBar-Simulation-Maenner-Frauen-Patch.txt" "$HOME/Developer/statbar-bundesliga-20261129-084253" --apply
3. cd "$HOME/Developer/statbar-bundesliga-20261129-084253"
4. swift test
5. bash scripts/build_hsv_analysis.sh
6. Erst bei Erfolg StatBar vollständig beenden, dann bash scripts/install_matchday.sh

Der Patch prüft die Quellstände vor Änderungen und führt auf dem Mac zunächst eine Swift-Syntaxprüfung der geänderten Swift-Dateien aus. Eine Sicherung liegt im Projekt unter .simulation-liga-backups. Ein Parserlauf ist keine vollständige Typprüfung; erst swift test und der Release-Build leisten die native Prüfung.

## Rücknahme nur dieses Zusatzpatches
python3 "$HOME/Downloads/StatBar-Simulation-Maenner-Frauen-Patch.txt" "$HOME/Developer/statbar-bundesliga-20261129-084253" --restore-latest
Danach erneut testen, bauen und installieren. Rücknahme verweigert das Überschreiben nachträglich veränderter Dateien.

## Manuelle Abnahme
- [ ] swift test und Release-Build erfolgreich.
- [ ] Simulator über Hauptmenü, Dropdown und Einstellungen erreichbar; Umschalter sichtbar.
- [ ] Männer zeigen 18 Vereine/9 Partien und Delta16/17/18, Frauen 14/7 und Delta13/14.
- [ ] Je Liga unterschiedliche Fixierungen setzen; mehrfach hin-/herschalten: Eingaben erhalten, keine Vermischung.
- [ ] Live-Modus je Liga unterschiedlich wählen, erneut wechseln: Einstellung bleibt pro Sitzung.
- [ ] Wechsel während Laden/Optimieren: keine verspätete Antwort überschreibt die andere Sitzung.
- [ ] Neue Daten nur nach Übernehmen einspielen; erledigte Annahmen fallen nach dem bisherigen Verfahren weg.
- [ ] Bereits in der Quelle enthaltene Zwischenstände auch bei Frauen nicht doppelt addieren.
- [ ] Fehlende/veraltete/abweichende Frauenquelle meldet Problem, keine Ersatzrechnung mit Männerdaten.
- [ ] Fenster schließen/öffnen bewahrt Sitzungen im selben App-Lauf; komplettes App-Beenden beendet die In-Memory-Szenarien.
