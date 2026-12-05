# StatBar macOS Build 17: Mein HSV kompakt

Ausgangsstand: Build 16. Notch-Verbindung und Titelleistenkorrekturen bleiben erhalten.

## Darstellung
Kompakter Kopf mit tatsaechlich gemeldetem HSV-Spielstand, Basisdaten und Zeit des Abrufs.
Kurze Bestfall-Zusammenfassung und Modellhinweise hinter dem Info-Knopf.
Alle Partien bleiben in der Spieleansicht sichtbar. Pro offener relevanter Partie eine flache Zeile
mit 1/X/2-Vergleichsfeldern; Werte sind HSV-Punkte / Abstand zum Vergleichsplatz.
Blau kennzeichnet unveraendert das Ergebnis im Tabellenbeispiel, nicht den tatsaechlichen Spielausgang.
Vollstaendige Rang-/Punktedetails bleiben ueber den Info-Knopf jeder offenen Partie erreichbar.
Endstaende und neutrale Partien brauchen keine drei grossen Karten mehr.

Ab 760 logischen Inhaltspunkten Spiele links, Tabelle rechts. Darunter Umschaltung Spiele/Tabelle,
keine lange Tabelle unter der gesamten Spielliste. In der breiten Ansicht getrennte Scrollbereiche.
Die Tabelle behaelt alle Vereine und Werte; lange Vereinsnamen werden einzeilig mit Tooltip dargestellt.
Vorhandene transparente Oberflaechen bleiben erhalten; keine erzwungene deckende Fensterdarstellung.

## Datenwahrheit
Spielstand wird ausschliesslich aus den gemeldeten Torfeldern formatiert; fehlende Werte werden nicht zu 0:0.
Gemeldete Zwischenstaende sind mit Stern und unbestaetigtem laufendem Status gekennzeichnet.
Das Ergebnispaket bleibt ein Punkte-Rechenbeispiel, keine Ergebnisprognose und keine Live-Tabelle.
Optimizer, Projektion, Farbbewertung, Polling, Frischepruefung und Spoilerschutz werden nicht umgangen.

## Pruefung
Zehn neue Praesentationstests. 36 vorhandene Workspace-Tests bleiben erhalten;
eine Geometrie-Erwartung wird an die neuen definierten Spaltenbreiten angepasst.
Swift-Tests, nativer Build, Signatur-/Intent-/Archivpruefung laufen lokal vor dem Git-Upload.
Die sichtbare Darstellung, Barrierefreiheit und echte Fensteranpassung muessen danach am Mac geprueft werden.
Keine automatische Installation, kein Merge nach main, kein Release, kein Widget-/iOS-Code geaendert.

Ausgangscommit: `7aa9972d5283956a7e04d4c8c21fba2d789f8054`.
Neuer Branch: `snapshot/build17-mein-hsv-kompakt-20261205`.
