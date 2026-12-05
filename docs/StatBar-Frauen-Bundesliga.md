# StatBar – Frauen-Bundesliga v1

## Enthalten
- Zusätzliche eigenständige Liga Frauen-Bundesliga (intern ger.1.w, OpenLigaDB-Shortcut ffb1).
- Spielplan, Ergebnisse, Spieldetails, Vereinsseiten und vorläufige Tabellen über die bestehende OpenLigaDB-Anbindung, soweit in der Quelle verfügbar.
- 14er-Tabelle mit ausdrücklich ligaabhängiger Rangvergleichsprüfung; eine unvollständige 14er-Männertabelle wird nicht als vollständig akzeptiert.
- Frauen-Bundesliga im Tabellenfenster und als eigener Konferenz-Reiter.
- Eigene Bezeichnung Hamburger SV (Frauen), Favorit HSV-F. Auch alle anderen Frauenvereine bekommen (Frauen), damit der alte namensbasierte Favoritenschlüssel Männer und Frauen nicht vermischt.
- Liga wird beim nächsten Start einmalig aktiviert. HSV-Frauen werden als zusätzlicher Favorit ergänzt, sofern die zehn Plätze nicht bereits voll sind. Kein vorhandener Favorit wird entfernt. Spätere eigene Deaktivierung wird respektiert.
- Neutraler HSV-Frauen-Kompaktkopf mit Platz und Punkten; keine falsche Delta16-Anzeige für eine 14er-Liga.
- Bisherige HSV-Analyse und der 18er-Simulator bleiben Männer-Auswertungen; die Simulator-Zugänge werden entsprechend beschriftet. Keine Frauen-Simulation oder automatische Übertragung der Männer-Abstiegslogik behauptet.

## Datenquellenprüfung
Die OpenLigaDB-Ligenübersicht führt für 2026/27 den Shortcut ffb1. Die HSV-Vereinsseite bestätigt die HSV-Frauen in einer 14er-Bundesliga. Direkte API-Antworten für die Frauenliga konnten in dieser Umgebung nicht abgerufen werden. Deswegen sind Aktualität, vollständiger API-Inhalt und Live-Pflege auf dem Mac praktisch zu prüfen. Keine neue kostenpflichtige Quelle.

## Installation
Nur diesen neuen Zusatzpatch anwenden. Er setzt den Gesamtausbau v2 und den vorhandenen Simulator voraus; alte Patches nicht wiederholen. Danach swift test und bash scripts/build_hsv_analysis.sh. StatBar beenden und bash scripts/install_matchday.sh.

## Prüfstand
22 neue Swift-Regressionstests ergänzt; kein nativer Swift-Testlauf, Release-Build oder macOS-UI-Test hier ausgeführt. Codeanker, Struktur, Patch-Sicherung/Rücknahme und Referenzfälle zur Namens- und Ligatrennung werden separat geprüft.

## Manuelle Abnahme
- [ ] Alle Swift-Tests und Release-Build erfolgreich.
- [ ] Nach Start ist Frauen-Bundesliga unter den Ligen vorhanden und aktiviert.
- [ ] HSV (Frauen) als eigenständiger Favorit; Männer-Favorit unverändert.
- [ ] Nur HSV-Frauen als Favorit wählt nicht versehentlich HSV-Männer und umgekehrt.
- [ ] Falls bereits zehn Favoriten: keine alten Favoriten entfernt; HSV-Frauen über Suche manuell auswählbar, sobald ein Platz frei ist.
- [ ] Spielplan und Tabelle tatsächlich von ffb1 abrufbar, 14 Vereine und korrekte Saison.
- [ ] Spiel-, Vereins- und Formularansichten verwenden dieselben Frauennamen; Wappen und Ergebnisse plausibel.
- [ ] Frauen-Tabelle im breiten Fenster sowie im Konferenz-Reiter verfügbar.
- [ ] Kein Platz-16-Abstand in der Frauenansicht.
- [ ] Eigene Deaktivierung der Frauenliga bleibt nach Neustart erhalten.
- [ ] Männer-Simulator bleibt auf Männer-Bundesliga beschränkt, sämtliche bisherigen Live-Basis-Funktionen unverändert.
