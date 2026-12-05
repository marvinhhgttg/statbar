# StatBar – Spielmitteilungen v2

Neue Funktionen:
- Lokale Anstoß-Erinnerung, standardmäßig 15 Minuten; 5/10/15/30 wählbar.
- Optional zusätzlich fünf Minuten vorher und separater geplanter Spielbeginn.
- Native Vormerkung über UNCalendarNotificationTrigger. Bei neuen Quellterminen
  ersetzen; eigene obsolete Requests entfernen. Nur eigene Namespace-IDs anfassen.
- Maximal nächste 40 Erinnerungen innerhalb von sieben Tagen; keine sofortige
  Nachholung bereits verpasster Erinnerungszeitpunkte. macOS kann bei geschlossener
  App ausliefern. Geschlossene App kennt jedoch keine geänderten Termine;
  Berechtigung, Fokus und Ruhezustand können Anzeigen verzögern/verhindern.
  Vordergrund-Anzeigen deutlich verspäteter Erinnerungen werden unterdrückt.
- Bestehende Ein/Aus-Werte für Erinnerungen, Tore und Endergebnisse respektieren.
  Ohne vorhandenen Wert sind die neuen Schalter standardmäßig aktiviert.
- Filter standardmäßig gefolgte Vereine plus Pins, nur aktivierte Ligen.
  Ohne Favorit/Pins bei aktivem Filter keine Spielmeldungen.
- Persistenter Vergleichsstand: erster Datenstand stumm, keine Neustart-Duplikate
  gleicher Zustände. Registrierungsliste wird sieben Tage gehalten.
- Einzelne Tore nur mit neuem Spielstand UND passendem Toreintrag aus vorhandener
  OpenLigaDB-Detailabfrage. Sonst neutraler Spielstandhinweis. Keine KI nötig.
- Sprünge nach Pause über drei Minuten werden als eine Aktualisierung markiert;
  kein angeblich frischer Torsturm. Alte Partien über sechs Stunden still.
- Spielstandsenkung und Änderungen eines bereits finalen Ergebnisses sind
  Korrekturen, kein Tor und keine behauptete VAR-Entscheidung.
- Endergebnis nur bei entsprechender Quellmeldung. Klick öffnet die betroffene
  Partie; HSV-Analyse-Mitteilungen öffnen weiterhin den Bericht.
- Stale-Daten lösen keine Ereignisse aus. Bestehende zukünftige Erinnerungen
  werden bei bloßem Quellenfehler soweit ihre Einstellungen weiter passen bewahrt.
- Abruffenster 15 Minuten vor bis drei Stunden nach geplanter Anstoßzeit; gewählte
  aktive Geschwindigkeit, mindestens 60 Sekunden. Kein bestätigter Live-Status
  daraus abgeleitet. Annäherung ans Fenster auch aus langem Idle-Intervall.
  Fehler-Backoff und vorhandener gemeinsamer Provider bleiben erhalten.

NICHT VERFÜGBAR:
Rote und Gelb-Rote Karten: keine angebundene Ereignisquelle. Schalter bewusst
gesperrt; kein vortäuschendes Feature. Keine tatsächlichen Anstoß-/Halbzeitmeldungen
aus Uhrzeit/Platzhaltern. Für Karten ist eine zusätzliche zuverlässige Quelle nötig.
Keine kostenpflichtige Quelle und kein ESPN automatisch eingebaut.

macOS-Berechtigung in Einstellungen anfragen, Testmitteilung ausprobieren.
Standard-Mitteilungen respektieren Fokus, kein Umgehen als zeitkritisch.
Betriebssystem-Annahme einer Mitteilung ist keine Bestätigung, dass ein Banner
sichtbar war. Eine Erstregistrierung kann bei fehlender Berechtigung unsichtbar
bleiben; alte Spielereignisse werden nach Freigabe nicht erneut aufgerollt.

Installer ändert gezielt drei Funktionen/Dateien in NotificationService,
DataRefreshManager und SettingsView, legt Logik/Engine/UI/Tests an. Vollständiges
Backup vorher unter .spielmitteilungen-backups. Alte Benachrichtigungs-Builder
bleiben aus Kompatibilitätsgründen im Quelltext, werden vom neuen Prozess nicht
mehr aufgerufen. Einmalige Versionumstellung initialisiert einen neuen Baseline-
speicher; keine alten Live-Ereignisse werden beim ersten Lauf nachgesendet.

Ohne --apply Vorschau. Syntaxprüfung auf dem Mac vor Schreiben. --restore
SICHERUNGSORDNER stellt nur diesen Quellpatch wieder her, falls seitdem nichts
nachträglich bearbeitet wurde; danach neu bauen.
Bauen: swift test && bash scripts/build_hsv_analysis.sh
Nach erfolgreichem Build StatBar beenden, dann bash scripts/install_matchday.sh.
Keine automatische Installation und kein GitHub-Push.

Prüfstatus: 30 neue XCTest-Tests enthalten. Python-Installer und Backup/Restore
gegen die verfügbaren Quellstände geprüft, Rechen-/Zeitgrenzen referenziell
geprüft. KEIN macOS-Compiler, keine echte Benachrichtigung in dieser Umgebung
ausgeführt. Tatsächlicher Swift-Build und Zustellung auf dem Ziel-Mac ausstehend.
