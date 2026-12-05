# StatBar – OpenLigaDB-Features (lokaler Patch)

Enthalten: Tabellen mit beiden Vereinen markiert im Spieldetail; bis zu fünf frühere
Ergebnisse pro Verein; direkte Duelle innerhalb der verfügbaren aktuellen Ligasaison;
Spieldetail auch vor Anpfiff; gemeinsame Fokusauswahl für Menüleiste, Notch und Popup;
Fokusbonus für knappe gemeldete Zwischenstände ohne erfundenen Live-Status;
Anstoß-Erinnerung während die App läuft im Fünf-Minuten-Fenster vor geplantem Beginn;
Spielstandänderungs-Hinweise einschließlich erstem gemeldeten Nichtnull-Stand;
klare Quellen-/Verfügbarkeitshinweise; realistische Aktualisierungsbeschriftung.

Grenzen: Kein bestätigter Anstoß durch eine Uhrzeit. Keine laufende Spielminute.
Keine Karten, Auswechslungen, Aufstellungen, Ballbesitz- oder Schussdaten angebunden.
Keine zusätzlichen Ligen oder Anbieter. Kein ESPN wieder aktiviert. Keine vollständige
Funktionsgleichheit mit der ursprünglichen README. Tabellenstand ist aktuell, nicht
historisch zum geöffneten Spiel. Form/Duelle enthalten keine späteren Spiele, keine
Spiele anderer Ligen oder vorheriger Spielzeiten. Fehlende Resultate werden übersprungen.

Erinnerungen sind polling-basiert: macOS-Mitteilungen müssen erlaubt sein, die App muss
laufen, wach sein und aktualisieren. Keine garantierte Lieferung bei Ruhezustand oder
Offline-Ausfall. Akkusparend prüft nahe am Anstoß alle 120 s; Normal/Schnell alle 60 s.
Eine geänderte Anstoßzeit kann eine erneute Erinnerung auslösen.

Installation: heruntergeladene TXT-Datei mit python3 ausführen (ohne --apply zunächst
nur Vorschau). Beim Anwenden wird ein Backup unter .feature-backups erstellt und eine
Swift-Syntaxprüfung ausgeführt. Danach swift test && make && codesign --verify --deep
--strict build/StatBar.app ausführen. Keine automatische Installation, kein GitHub-Push.

Prüfung bei Erstellung: Python-Installer geprüft, Payload-Roundtrip geprüft, Hash-Schutz
und Backup/Restore mit einer Projektkopie geprüft. KEIN macOS-Compiler verfügbar; die
neuen Swift-Tests sind beigelegt, aber hier nicht ausgeführt.
