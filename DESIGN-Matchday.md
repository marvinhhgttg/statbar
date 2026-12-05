# StatBar Matchday – Design-Patch v1

Ausgangsstand: UI-Export 2026-11-29 10:17. Installer enthält die fertigen
Oberflächen und SHA-256-Ausgangsprüfungen; keine Abhängigkeit von alten Patch-TXT.

Neue gemeinsame native macOS-Flächen für Hell/Dunkel, Systemakzent, abgestimmte
Radien, weniger Glas und klarere Typografie. Hoher Kontrast wird beim GroupBox-
Rahmen berücksichtigt. Große Schrift nutzt den bestehenden StatBarLargeText-Key.

Popup: Heim links/Auswärts rechts, großer Spielstand in der Mitte. Echte gemeldete
Nullstände bleiben darstellbar, fehlende Werte bleiben Striche. Markierung Auswahl
und Aktualisierung, vorhandene Pin-/Kalenderaktionen rechts unverändert. Breite
420 und maximaler Höhenvertrag 520 bleiben unverändert. Refresh oben, Konferenz
und HSV-Check unten. Alle bisherigen Filter und Overflow-Aktionen bleiben erhalten.

Konferenz/Meine Vereine: größere Standardfenster, gestalteter Kopfbereich,
Spielkarten für normale Zeilen, kompakte Pins bleiben platzsparend. Formfarben
S/U/N bleiben grün/grau/rot. Vereinswappen im Kopf, ruhigere Vereinskarten.

HSV-Bericht: adaptiver Aktionskopf, Statusfläche, vier Kennzahlkarten, lesbarer
Fließtext und begrenzte Zeilenbreite. Vergleich und Restspieltag bleiben vollständig
erhalten. Alte Berichte brauchen keine neue Berechnung für die reine Darstellung.

Einstellungen: gruppierte Abschnitte mit Symbolen, Notch-Einstellungen in eigener
Karte, vergrößerbares Fenster 640x760. Spiel-/Vereinsdetails erhalten passende
Headerkarten. Verbliebene statische englische UI-Texte werden teilweise ergänzt
übersetzt; dynamische Werte aus anderen Dateien werden nicht umgeschrieben.

Notch: nur Kontur/Rundung und Hinweis-Kontrast. Controller, Framing, Timer,
Vorschau, Kontextmenüs und Klickaktionen sind bytegleich zum Export erhalten.
Keine Änderung der Datenanbieter, Berechnungen, KI-Prompts, Modelle, Automatik
oder gespeicherten Berichte. Keine neue Spieluhr, keine Downloads von Modellen.

Anwendung ohne --apply ist Vorschau. Mit --apply Sicherung unter
.matchday-design-backups; Unbekanntes wird nicht überschrieben. Syntaxprüfung
mit xcrun swiftc -frontend -parse vor Schreiben. --restore SICHERUNGSORDNER
stellt diesen Quellpatch wieder her, sofern danach keine Dateien editiert wurden.
Anschließend den gewünschten Stand neu bauen.

Bauen: swift test && bash scripts/build_hsv_analysis.sh
Installieren optional: StatBar beenden, dann bash scripts/install_matchday.sh
Installer verändert nur Quellen, Tests, diese Dokumentation und den Installations-
helfer. Keine automatische App-Installation und kein GitHub-Push.

14 zusätzliche Präsentationstests enthalten; aufbauend auf 132 sind 146 zu erwarten.
Python-Installer, Ausgangshashes gegen den Export, Backup/Restore, Schutz gegen
spätere Änderungen, Shell-Syntax, Klammer-/Stringprüfung, Erhalt der Popup-Aktion
und Erhalt des Notch-Controllers wurden geprüft. Kein macOS-Compiler und kein
gerenderter Screenshot in der Erstellungsumgebung: echter Swift-Build, Dark/Light-
Sichtprüfung und Test auf dem Ziel-Mac stehen noch aus.
