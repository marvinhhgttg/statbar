# StatBar Build 21: untere Tabellenabstaende als Tie-Break

Absichern: gewaehlter Abstand, Punkterang, HSV-Punkte, danach alle weiteren Tabellenplaetze unter dem Vergleichsplatz in Reihenfolge.
Nach oben: Punkterang, gewaehlter Abstand, HSV-Punkte, danach weitere untere Abstaende.
Maenner standardmaessig: 16, Punkterang, HSV-Punkte, 17/18. Frauen: 13, Punkterang, HSV-Punkte, 14. Keine erfundenen Plaetze.
Gilt fuer aktuelle Mein-HSV-Einzelwerte, Spieltagscheck, Konkurrenzempfehlungen, Wunschpaket und dessen Nachweis. Die freie Simulation verwendet dieselbe Absichern-Reihenfolge fuer ihre Liga.
App und Widget verwenden identische reine Rankingfunktionen und 64 gemeinsame Testvektoren. Widget uebernimmt Ziel und Vergleichsplatz aus der App; anders konfigurrierte Caches werden nicht wiederverwendet.
Widget-Snapshots bleiben datiert und unterliegen macOS-Zeitplanung; keine behauptete zeitgleiche oder garantierte Live-Anzeige.
Historische Berichte, ihre Punktprojektion und gespeicherte Texte bleiben unveraendert.
20 neue App-Tests, 12 neue Widget-Tests. Bestehende Architekturtests bilden explizit geaenderte Vertragsregeln ab; keine deaktivierten Tests. Simulatorbenchmark unabhaengig ueber 19683 Faelle nachgerechnet, weiterhin 81 Optima.
WidgetPackage enthaelt nun den expliziten Paket-Quellstand. Das lokal aktive Paket wird NICHT verschoben; der lokale Build liest weiter integration.json.
Bauhelfer ist eigenstaendig und benoetigt keine vorherigen Build-Helfer.
Keine Installation, kein Merge nach main, kein Release. Sichtpruefung auf dem Mac noch offen.

Basis: b607306dbcc2372fde3aa416d1b2c6eeab3baedd
Branch: snapshot/build21-hsv-abstiegskampf-20261205
