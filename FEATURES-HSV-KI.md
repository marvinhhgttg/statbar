# HSV-KI-Spieltagscheck mit lokalem Ollama

## Bedienung
Meine Vereine → Hamburger SV → HSV-KI-Spieltagscheck oder StatBar-Einstellungen →
HSV-KI-Spieltagscheck. Modelle prüfen, vorhandenes lokales Textmodell wählen,
Jetzt analysieren. Es wird nichts heruntergeladen; Ollama muss wie bisher laufen.
Beim ersten Modellabruf wird ein kleinerer vorhandener Kandidat vorausgewählt.
Modellmetadaten werden vor Generierung auf Remote-/Textfähigkeit geprüft.

## Automatik
Standard nach Installation: aktiviert, Fr/Sa/So 07:00 Europe/Berlin. App muss laufen.
Gleicher Tag wird nach Aufwachen/App-Start nachgeholt, keine Serie vergangener Tage.
Ohne erkannte Bundesliga-Partie im zugehörigen Fr–So wird übersprungen.
Englische Wochen erzeugen keine zusätzlichen Tage. Maximal drei automatische
Quellen-/Speicherfehler-Versuche pro Tag, mindestens 30 Minuten Abstand.
Ollama-Ausfall bei vorhandenen Quellen: regelbasierter Bericht, ausdrücklich keine KI.
Quellenfehler/widersprüchliche Tabelle: keine neue Analyse, vorherige bleibt erhalten.
Fertige automatische Berichte können eine macOS-Mitteilung auslösen; Berechtigung
muss erlaubt sein. Klick öffnet das Analysefenster. Bestehende Mail-Automatik bleibt
unverändert. Montag ist NICHT standardmäßig aktiviert.

## Berechnungen
Abstand zum jeweiligen Platz 16, dann zu Platz 17 und 18, danach Punkterang nach oben.
Drei HSV-Szenarien berücksichtigen die Punkte des Gegners ebenfalls. Andere Spiele
werden einzeln in drei Varianten gerechnet; kein kombiniert optimiertes Paket.
Tordifferenzen künftiger Ergebnisse werden NICHT erfunden: Punkterang als Spanne.
Keine Prognose, Wahrscheinlichkeit oder Sportwettenempfehlung. Alle Zahlen in den
nativen Tabellen kommen aus Quellwerten und Swift-Berechnungen, nicht aus dem Modell.
KI-Einordnung ist getrennt und kann Fehler enthalten. Keine Nachrichtenrecherche,
keine Aufstellungen/Verletzungen, kein bestätigter Anstoß oder laufende Spielminute.

## Datenschutz und Grenzen
Nur Loopback-Ollama-Adressen (127.0.0.1, localhost, ::1), keine LAN-/Cloud-Adresse.
HTTP-Weiterleitungen werden nicht verfolgt. Erkannte Cloud-/Embedding-Kandidaten
werden ausgefiltert; Remote-Metadaten im Modell werden vor Generierung abgewiesen.
Kein API-Key, kein Modell-Pull, keine Änderungen an Server/Origins/LaunchAgents.
Ein lokal vom Benutzer konfigurierter Proxy/Server bleibt Vertrauenssache.
Fußballdaten weiterhin OpenLigaDB über bestehende Cache-/Drosselungslogik.
Berichte lokal in Application Support/StatBar/HSV-Spieltagscheck; letzte 20 werden
aufbewahrt. Frühere Berichte über Auswahlfeld öffnen. Bei Speichern wird der neue
Bericht atomar geschrieben; alte app-eigene Berichte werden anschließend reduziert.

## Bauen
Die bisherigen TXT-Dateien StatBar-Features-Patch.txt und StatBar-Komfort-Patch.txt
in Downloads behalten. Der Installer liest daraus JSON per AST, ohne deren Code
auszuführen, rekonstruiert den erwarteten aktuellen Quellstand und prüft ihn.
Die optionale letzte Formfarben-Korrektur unter Meine Vereine wird erkannt und bleibt
erhalten. Keine Änderung am bestehenden Notch-Layout.
Ohne --apply Vorschau; mit --apply Sicherung unter .hsv-analysis-backups.
Danach: swift test && bash scripts/build_hsv_analysis.sh
Der neue Build-Helfer ruft make auf, erlaubt lokale Netzwerkverbindungen per
NSAllowsLocalNetworking im erzeugten App-Bundle und signiert/verifiziert erneut.
Er deaktiviert ATS NICHT allgemein. Künftig für diesen Build ebenfalls den Helfer
benutzen; ein bloßes make kann die Bundle-Einstellung wieder zurücksetzen.
Keine automatische Installation und kein GitHub-Push.
--restore SICHERUNGSORDNER nimmt nur diesen Quellpatch zurück; anschließend neu bauen.

## Prüfstatus
28 neue XCTest-Tests enthalten: Punkte, Szenarien, Gleichwertigkeit, Datenvalidierung,
Zeitplan inklusive Sommerzeit, Loopback-Validierung und Kandidatenfilter.
Python-Installer/Backup/Restore, Extraktion der alten Patchdaten, Quellenanker und
Farben-Varianten sind geprüft. Referenzrechnungen und Sommerzeitgrenzen in Python
geprüft. KEIN macOS-Compiler und KEIN Zugriff auf den Ollama-Server des Nutzers in
der Erstellungsumgebung: Swift-Build und echter Modellaufruf noch nicht getestet.
