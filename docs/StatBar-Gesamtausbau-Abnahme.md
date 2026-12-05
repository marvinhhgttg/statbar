# StatBar Gesamtausbau v2 – Abnahme auf macOS

Noch nicht auf einem Mac ausgeführt. Jede Zeile erst nach eigener Prüfung abhaken.

## Vorbereiten
- [ ] Alten App-Build behalten; Installer-Sicherung notieren.
- [ ] `swift test` erfolgreich: 22 neue Tests, insgesamt 276 Testmethoden im gelieferten Stand.
- [ ] Release-Build und Codesign-Prüfung erfolgreich.
- [ ] In Einstellungen > Allgemein stimmt die Build-Kennung mit der Terminalausgabe überein.

## Menü und Scrollen
- [ ] Notch- und Icon-Menü unten ziehen: Spielkopf bleibt sichtbar, Breiten unverändert.
- [ ] Lange Tabelle scrollen: Spaltenüberschriften bleiben stehen.
- [ ] Tore > Tabelle/Form > Info > Tore: Position jedes Tabs wiederhergestellt.
- [ ] Neue, zuvor nicht geöffnete Partie beginnt oben.
- [ ] Beim Wiederöffnen derselben Partie bleibt der gespeicherte Bereich erhalten.
- [ ] Aktualisierung einer Tabelle verschiebt die Pixel-Scrollposition nicht (außer notwendiger Begrenzung nach Verkleinerung).
- [ ] Kompakt/Ausführlich wechseln; horizontaler Bildlauf der breiten Darstellung bewegt Überschrift und Zeilen gemeinsam.
- [ ] Kurzen Info-Tab wählen: kein riesiger leerer schwarzer Bereich.

## Tabellen und HSV
- [ ] Beide Bundesligen im Tabellenfenster auswählbar.
- [ ] Im Vordergrund an/aus: nur dieses Fenster ändert seine Fensterebene.
- [ ] Fenster schließen: keine weiteren periodischen Fenster-Abrufe; Wiederöffnen lädt neu.
- [ ] HSV-Kompaktblick: Platz, Punkte, Delta16 und nächster eindeutig zukünftiger Gegner plausibel.
- [ ] HSV-Umfeld zeigt HSV und bis zu zwei Nachbarn pro Seite; ganze Tabelle wiederherstellbar.
- [ ] Pfeile nennen Datum/Uhrzeit ihrer gespeicherten Ansicht, keinen erfundenen Vor-Anpfiff-Stand.
- [ ] Vergleich hier beginnen setzt genau diese Vergleichsbasis zurück.
- [ ] Noch nicht frische/unvollständige Tabelle erzeugt keine neue Vergleichsbasis.

## Änderungen, Quelle und Fehler
- [ ] 0:2: Heimmannschaft rot, Gast grün; beide Ergebnisplaketten bleiben 0:2.
- [ ] 1:1: beide grau. Kein Ergebnis ohne gemeldeten Zwischenstand.
- [ ] Änderung hebt nur betroffene Rang-, Punkte- und Ergebniszellen kurz hervor.
- [ ] Systemoption Bewegung reduzieren: keine Übergangsanimation der Hervorhebung.
- [ ] Zurückgenommener Treffer heißt Ergebniskorrektur, nicht Tor.
- [ ] Offline: gespeicherter Stand klar erkennbar, Live-Markierungen ausgeblendet.
- [ ] Abrufausfall/Quellenkonflikt: kein doppeltes Einrechnen; Details erklären den Stand.
- [ ] Ruhezustand/Aufwachen und externen Monitor an-/abstecken prüfen.
- [ ] Tabellenfenster, Konferenz und Menüs zeigen nach Aktualisierung denselben Ligastand.

## Grenzen
Grüne/graue/rote Plaketten beruhen auf gemeldeten Zwischenständen. Der tatsächliche Laufend-Status bleibt unbestätigt. Vergleichspfeile beziehen sich auf eine benannte gespeicherte Tabellenansicht. Netzabruf ist nicht Änderungszeit der Quelle. Keine zusätzliche Datenquelle oder kostenpflichtige API eingebaut.
