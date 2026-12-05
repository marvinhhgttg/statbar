# HSV-Spieltagscheck – Berichtserweiterung v1

Ergänzung zum vorhandenen, erfolgreich gebauten HSV-/Ollama-Patch. Kein Ersatz der
bisherigen Tabellen, Form, KI-Einordnung und isolierten Szenarien.

NEU
- Rechnerisches Fazit direkt oben; Einstellungen standardmäßig eingeklappt.
- Vergleich zum jüngsten gespeicherten, früheren Quellenstand derselben Saison und
  desselben Spieltags: HSV-Punkte/Rang, Platz-16-Punkte und Abstand. Ohne passenden
  Bericht kein erfundener Freitagssnapshot. Quellenkorrekturen sind möglich.
- Fertige Partien mit Endstand, 3/1/0-Punktevergabe und Markierung Neu seit letztem
  Check, wenn der frühere Bericht die Partie noch offen enthielt.
- Optional isolierter Δ16-Effekt im aktuellen Tabellenumfeld: aktuelle Tabelle
  minus nur die Punkte dieses Ergebnisses. Das ist kein historischer Ablauf;
  diese Effekte dürfen nicht addiert werden. Fehlende Scores bleiben fehlend.
- Alle 1/X/2-Kombinationen der offenen Partien gemeinsam, mit Min/Max für Δ16,
  Δ17/18 und Punkterang-Spanne. Ein regulärer Spieltag mit neun offenen Partien
  umfasst 19.683 Kombinationen. Berechnung außerhalb des UI-Hauptthreads, abbrechbar.
- Zusätzlicher Heute-Korridor verändert nur heute terminierte offene Partien des
  ausgewählten Spieltags, andere Werte bleiben unverändert. Kein Versprechen über
  verspätete Quellenmeldungen, andere Spieltage oder die reale Zukunft.
- Drei HSV-Ausgänge jeweils gemeinsam mit den übrigen Restspielen.
- Ein Beispiel eines gemeinsam optimalen Ergebnispakets plus Anzahl gleichwertiger
  Pakete; maximiert Δ16, dann Δ17/18, dann günstigere Punkterang-Spanne.
- Isolierte Wünsche bleiben separat und bekommen eine kurze berechnete Begründung.
  Heimsieg/Auswärtssieg gleich bevorzugt wird als Kein Unentschieden bezeichnet.

SICHERHEIT DER AUSSAGEN
Gemeinsame Varianten werden nur freigegeben, wenn die Tabelle in Punkten und
Spielanzahl für ALLE Vereine aus den als beendet gemeldeten Saisonspielen
nachvollziehbar ist. Quellenverzug, fehlende Resultate, Punktabzüge oder ein
unvollständiger/uneindeutiger Rundenbestand können die Freigabe verhindern.
In diesem Fall bleibt die restliche Analyse erhalten, aber keine Festlegung wird
erfunden. Bereits vorhandene alte Berichte werden nicht mit heutigen Daten vermischt.
Negative Abstände bedeuten Rückstand. Min-/Max-Werte unterschiedlicher Spalten
können aus unterschiedlichen Kombinationen stammen. Keine exakten künftigen
Tordifferenzen, Wahrscheinlichkeiten oder Platzierungen behauptet.

OLLAMA
Der zusätzliche Kontext wird dem bestehenden lokalen Modell mitgegeben. Native
Zahlen stammen aus Code, nicht vom Modell. KI bleibt als fehlbare Einordnung
gekennzeichnet. Kein weiterer Anbieter und keine Nachrichtenrecherche eingebaut.
Keine Mail wird gelesen/geschrieben/versendet durch die App. Die drei Mails waren
inhaltliche Vorlagen, ihre damaligen Ergebnisse werden nicht fest einprogrammiert.
Zeitplan, Modellwahl, Notch und bisherige Formfarben bleiben unverändert.

INSTALLATION
StatBar-HSV-KI-Patch.txt in Downloads behalten: Der neue Installer liest dessen
JSON-Daten per AST, ohne seinen Code auszuführen. --base-patch PFAD erlaubt einen
anderen Ort. Ohne --apply nur Vorschau; Anwendung mit Backup .hsv-report-backups.
Danach swift test && bash scripts/build_hsv_analysis.sh. Noch keine automatische
Installation. --restore SICHERUNGSORDNER stellt den vorigen Quellstand wieder her,
sofern nachträglich keine Dateien editiert wurden; danach neu bauen.
Nach Installation einmal Jetzt analysieren wählen, um den erweiterten Bericht zu
erstellen. Ein schon für heute gespeicherter Lauf wird nicht automatisch dupliziert.

PRÜFSTATUS
28 neue XCTest-Tests enthalten, inklusive neun offener Partien, gemeinsamen
Varianten, Heute-Abgrenzung, Quellabgleich und alter JSON-Berichte.
Installer, Backup/Restore und Eingriffsschutz in temporärer Projektkopie geprüft.
Referenzberechnungen für 19.683 Kombinationen in Python geprüft.
Kein macOS-Swift-Compiler verfügbar: keine Behauptung eines erfolgreichen Swift-
Builds oder echten Modellaufrufs vor dem Test auf dem Ziel-Mac.
