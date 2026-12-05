# StatBar macOS Build 15: native Titelleisten-Kontraste

Ausgangsstand: Build 14 R2.
Fenstertitel und native Fensterknoepfe erscheinen laut Nutzer auch nach Anklicken zu blass.
Die urspruengliche Ursache ist damit nicht abschliessend nachgewiesen.
Dieser gezielte Korrekturversuch laesst AppKit den nativen Titelleistenhintergrund wieder zeichnen
und stellt die eigene Deckkraft der drei Standard-Fensterknoepfe auf 1.
Der gemeinsame transparente Fensterhintergrund und sein Regler bleiben unveraendert.
Die zusaetzliche native Titelleistenflaeche darf fuer Lesbarkeit einen anderen wahrgenommenen Kontrast haben;
eine exakt gleiche Pixel-Deckkraft wie im Fensterinhalt wird nicht behauptet.

Keine Aenderung der globalen Fensterdeckkraft, von Fensterlevel,
Bedienbarkeit der Knoepfe, Popup-Animationen oder Widget-/iOS-Code.
Der Geometrieerhalt aus R2 bleibt bestehen.

Drei neue native Regressionstests; bestehende Rahmen-/Alpha-/Paneltests bleiben erhalten.
Die alte Erwartung einer unterdrueckten Titelleistenflaeche wird gezielt auf native Hintergrundzeichnung angepasst.
Testergebnisse, Build-, Signatur-, Intent- und Archivpruefung stehen im Build-15-Bericht.
Der Upload-Helfer prueft diese Erfolgsfelder vor dem Push.
Die sichtbare Darstellung, Aktivierung und dauerhafte Stabilitaet sind dadurch nicht bestaetigt.
Keine automatische Installation; kein Merge nach main; kein GitHub Release.

Ausgangscommit: `9509130ce13cb208a5d31cf6609fc9ab82e8d05e`.
Neuer Branch: `snapshot/build15-fensterkontrast-20261205`.
