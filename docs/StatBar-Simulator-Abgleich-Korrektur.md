# StatBar Simulator – Abgleich-Korrektur

## Was sich ändert
- Neu laden fordert die beiden Simulator-Quellen ohne den bisherigen 60-Sekunden-Anwendungscache an. Bestehende API-Sperren/Fehlerpausen bleiben wirksam.
- Vereinszuordnung beim Abgleich und für Simulator-Spielnamen erfolgt über OpenLigaDB-Team-IDs.
- Die Fehlermeldung zeigt konkrete Werte beider Bestände je betroffenem Verein.
- Eine abweichende Quelle wird nicht automatisch als aktuell ausgegeben.
- Neu: Nach ausdrücklicher Bestätigung kann eine ergebnisbasierte Simulatorbasis genutzt werden.

## Voraussetzungen der Ergebnisfortschreibung
Die bisherige Quellentabelle muss exakt zu einem nachweisbaren gemeinsamen Satz abgeschlossener Spiele passen: Spielanzahlen, Punkte, S/U/N, Tordifferenz und verfügbare Torwerte. Ein Spiel muss für beide Vereine gleichermaßen enthalten sein. Weitere ausdrücklich beendet gemeldete Spiele mit vollständigem Endergebnis werden genau einmal ergänzt. Die Reihenfolge der älteren Spiele muss anhand vorhandener Termine bestimmbar sein.

Nicht erlaubt: pauschales Übergehen beliebiger Abweichungen, Halbzeitwerte als Endstand, erfundene fehlende Spiele oder Entfernen nicht erklärter Punktabzüge. Neuere administrative Wertungen nach dem nachgewiesenen älteren Tabellenstand sind unbekannt; deshalb ist die Ergebnisbasis ausdrücklich nur eine Modellbasis der Simulation, keine bestätigte aktuelle Quellentabelle.

## Bedienung
Simulator öffnen > Daten neu laden.
Wenn ein Abgleichfehler verbleibt, zeigt er jetzt Tabelle und Endstände nebeneinander. Bei erkennbarem Tabellenrückstand optional Ergebnisbasis verwenden wählen und bestätigen. Die zusätzliche Prüfung kann den Start weiterhin ablehnen; die Detailmeldung erklärt den Grund.
Im erfolgreichen Ergebnis-Modus steht der Hinweis ERGEBNISBASIERTE SIMULATORBASIS bei den Quelldaten. Die echte Tabelle und der HSV-Spieltagscheck werden nicht verändert.

## Prüfstand
14 neue Swift-Regressionstests ergänzt, noch nicht auf macOS ausgeführt. Installer, Sicherung, Rücknahme, Codeanker und unabhängige Referenzfälle werden außerhalb macOS geprüft. Kein nativer Build und kein bestandener UI-Test behauptet.

## Reihenfolge
Erst Gesamtausbau v2 und Simulator-Grundpatch, dann diesen Korrekturpatch. Vorherige Patches nicht erneut anwenden. Anschließend swift test, bash scripts/build_hsv_analysis.sh; StatBar beenden und bash scripts/install_matchday.sh.
