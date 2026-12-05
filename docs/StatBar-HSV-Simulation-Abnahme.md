# HSV-Spieltags-Simulation v1 – Installation und Abnahme

## Reihenfolge
Zuerst den Gesamtausbau v2 anwenden. Der Zusatzpatch Tabelle/Form als Standardansicht darf davor oder danach angewandt werden: der Simulator verändert MatchDetailScene.swift nicht.
Anschließend diesen Simulator-Patch anwenden, swift test ausführen, mit scripts/build_hsv_analysis.sh bauen und mit scripts/install_matchday.sh installieren.
Keine früheren Patches erneut anwenden.

## Öffnen
Popup > Weitere Aktionen > Spieltags-Simulation.
Alternativ Einstellungen > Allgemein > Spieltags-Simulation öffnen.
Oder im HSV-Spieltagscheck über Simulation.

## Bedienung
- Datenbasis ist ein bewusst eingefrorener, abgeglichener Quellenstand.
- Ziel ist die nächste vollständig zukünftige, noch nicht begonnene HSV-Runde der 1. Bundesliga, nicht bloß das nächste Kalenderwochenende.
- Ohne offene andere Spiele im relevanten Zeitraum werden alle neun Zielspiele gemeinsam optimal vorbelegt.
- Noch offene Spiele außerhalb der Zielrunde bis zum letzten angesetzten Ziel-Anstoß verlangen zuerst ausdrückliche Zusatzannahmen. Keine Annahme wird als tatsächlicher Endstand behandelt.
- Auch wenn eines dieser Spiele während der Zielrunde liegt, wird es ausdrücklich ausgewiesen. Die Reihenfolge der angenommenen Punktevergaben verändert die Endpunktesumme nicht.
- Eigene Änderungen an einem Zielspiel setzen automatisch Fix. Die Tabelle reagiert sofort.
- Fix lösen erlaubt dem Optimierer, das Spiel wieder zu verändern.
- Rest optimal berechnen lässt fixierte Ergebnisse unangetastet.
- Alle Zielspiele optimal hebt die neun Fixierungen auf; Zusatzannahmen bleiben bestehen.
- Neue Zusatzannahmen verwerfen die bisherige Zielauswahl und berechnen sie nach vollständiger Auswahl neu.
- Daten neu laden verlangt bei bestehender Simulation eine Bestätigung. Bei Ladefehler bleibt der alte, klar datierte Stand erhalten.
- Schließen stoppt die laufende Optimierung. Die Auswahl bleibt bis zum Beenden der App erhalten. Kein automatisches Nachladen und kein Polling im Simulator.

## Manuell auf macOS prüfen (hier nicht ausgeführt)
- [ ] swift test: 30 neue Simulator-Tests erfolgreich, vorhandene Tests weiterhin erfolgreich.
- [ ] Release-Build und Codesign-Prüfung erfolgreich.
- [ ] Alle drei Einstiegspunkte öffnen dasselbe Simulatorfenster.
- [ ] Keine offenen Zusatzspiele: optimales Paket ohne Eingabe sichtbar.
- [ ] Offene Zusatzspiele: vor eigener Annahme keine erfundene optimale Zielrunde.
- [ ] HSV auswärts: Auswärtssieg gibt HSV drei Punkte und dem Gegner null.
- [ ] HSV auf Remis setzen: ein Punkt, Fix gesetzt, Abstand sofort aktualisiert.
- [ ] Rest optimal berechnen respektiert das HSV-Remis und alle übrigen Fixierungen.
- [ ] Alle Fixierungen: genau eine Kombination geprüft.
- [ ] Ohne Fixierungen: 19.683 Kombinationen geprüft.
- [ ] Rang 16 wird nach jeder Variante neu über alle Vereine bestimmt.
- [ ] Punktgleiche Teams zeigen Rangspannen, keine erfundenen Tordifferenzen.
- [ ] Schnelles Ändern mehrerer Eingaben: keine veralteten Rechenergebnisse überschreiben neuere Eingaben.
- [ ] Fenster während Rechnung schließen und erneut öffnen: kein verwaister Hintergrundlauf.
- [ ] Quellenfehler: kein neuer Basistabellenstand aus altem Cache behauptet.
- [ ] Neuladen nach echten Endständen: bereits enthaltene Punkte nicht doppelt vergeben.
- [ ] Echte Tabelle, gespeicherte HSV-Berichte, Spiel-Pins und E-Mail-Automatisierungen bleiben unverändert.
- [ ] Aktuelle Build-Kennung in Einstellungen mit Build-Ausgabe vergleichen.

## Grenzen
Nur Punkte und Spielanzahlen werden simuliert. Keine Torergebnisse, Tordifferenzen, Wahrscheinlichkeiten oder KI-Prognosen.
Priorität lexikografisch: Delta16, Delta17, Delta18, bester und schlechtester Punkterang.
Zahl gleichwertiger Optima bezieht sich auf alle diese Kriterien zusammen.
Quellenverzug, Punktabzüge, fehlende Endstände und inkonsistente Quelltabellen verhindern eine neue Basis. Es gibt keinen erfundenen historischen Tabellenstand.
Unvollständige Zielrunden, frühere undatierte offene Spiele und über mehr als zehn Tage gestreckte Zielrunden werden mit Erklärung abgewiesen.
Keine weitere Datenquelle, keine neue kostenpflichtige API, kein Ollama-Aufruf.

## Bereits außerhalb macOS geprüft
Python-Syntax der Installerlogik, strukturelle Swift-Prüfung, Patch-Sicherung und Wiederherstellung, Schutz vor doppeltem Anwenden sowie unabhängige vollständige Referenzrechnung mit 19.683 Kombinationen.
Diese Prüfungen sind kein nativer Swift-Build und keine bestandenen macOS-UI-Tests.
