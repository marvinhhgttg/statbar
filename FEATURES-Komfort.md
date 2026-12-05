# StatBar Komfort-Patch v1

## Neue Funktionen
- Bis zu 30 dauerhafte Spiel-Pins, separates Pin-Symbol; Klick auf eine Zeile öffnet Details.
- Konferenzfenster und kompakte Pin-Liste oben im Popup.
- Gemeinsame Auswahl von Menüleiste und zwei seitlichen Notch-Flächen.
- Optionale Rotation (5/10/15/30/60 s), manueller Wechsel und optionaler Vorrang bei
  neu gemeldeten Zwischenstandänderungen. Keine API-Abfrage pro Rotationsschritt.
- Beendete Pins bleiben standardmäßig erhalten; optionale Entfernung nach lokal
  erstmals beobachtetem Endstand (5/10/30/60 min). Deaktivierte Ligen pausieren Pins.
- Sichtbare erfolgreiche Netzabrufe von Ligaspieldaten, Quellenstand je Spiel,
  Offline-/Cache-Hinweise und separate Abrufdiagnose. Ein Cache-Hit erneuert keinen
  Netzabrufzeitstempel. Abrufzeit und Quellenänderung sind nicht identisch.
- Anklickbare Formkästchen; Spieldetail auch für ältere Spiele dieser Ligasaison.
- Umschalter Form vor dieser Partie / aktuelle Vereinsform bis heute.
- Notch dauerhaft an/aus, Breite 80–180 pt pro Seite, Kameraabstand 0–24 pt,
  Kürzel an/aus, zehn Sekunden deutlich markierte Vorschau ohne erfundenes Ergebnis.
- Meine Vereine: aktuelle Tabelle, letzte fünf Ergebnisse, jüngstes Ergebnis und
  nächste sechs Termine; der Export berücksichtigt alle verfügbaren zukünftigen
  Saisontermine. Daten nur aus aktivierten unterstützten Ligen.
- ICS-Kalenderexport für ein Spiel, Pins oder Vereins-Spielplan; bewusst einmalig,
  ohne Kalenderzugriff oder automatische Synchronisation. UTC-Termine, stabile UIDs,
  maskierte Texte und UTF-8-Zeilenfaltung. Zwei Stunden sind nur ein Planungsblock.

## Bedienung
Im Popup das Pin-Symbol neben einem Spiel benutzen. Ein weiterer Pin ersetzt nicht
den ersten. Konferenz über den neuen Button in der Fußzeile, Einstellungen oder
Rechtsklick auf die Notch öffnen. Menüleiste/Notch zeigen stets nur EINE Partie.
Zum manuellen Wechsel Pfeil/Eye-Button bzw. Rechtsklick auf die Notch verwenden.
Rotations- und Notch-Einstellungen im neuen Konferenzfenster unter Notch.
Formkästchen öffnen eine Begegnung; der Klick heftet sie NICHT automatisch an.

## Grenzen
Kein ESPN, kein weiterer Fußballanbieter und keine erfundene Live-Spielminute.
Keine zusätzlichen Ligen/Statistiken gegenüber dem vorigen Patch.
Zwei seitliche Panels; keine dauerhaft belegte Fläche unter der Kamera. Sie
reservieren keinen Menüleistenplatz: Überschneidungen mit anderen Apps sind möglich.
Keine garantierte Vollbild-Kompatibilität.
Alte gespeicherte Pins außerhalb des aktuellen 3-Tage/60-Tage-Abruffensters werden
als solche gekennzeichnet. Öffnen der Vereinsübersicht kann sie aus dem Saisonbestand
aktualisieren. Keinen alten Pin als frisch bestätigten Live-Stand interpretieren.
Form/Historie bleiben auf die verfügbare aktuelle Ligasaison begrenzt.

## Anwenden
TXT ist ein Python-Installer. Er liest die Daten des vorherigen Feature-Patches per
AST/JSON, OHNE dessen Python-Code auszuführen. Deshalb die frühere Datei
StatBar-Features-Patch.txt zunächst in Downloads behalten.
Ohne --apply nur Vorschau. Bei --apply: Quellstandprüfung, Swift-Syntaxprüfung,
Sicherung unter .komfort-backups, dann Änderungen. Anschließend swift test && make.
Keine automatische Installation, kein GitHub-Push.
--previous-patch PFAD erlaubt einen anderen Ort der vorherigen TXT-Datei.
--restore SICHERUNGSORDNER nimmt nur diesen Komfort-Patch zurück, solange seine
Dateien nachträglich nicht editiert wurden.

## Prüfstatus
26 neue XCTest-Tests beigelegt. Python-Installer, sichere Payload-Extraktion,
Transformationsanker, Backup/Restore und Schutz nachträglicher Änderungen geprüft.
Kein macOS-Swift-Compiler verfügbar: weder Swift-Tests noch Release-Build hier
ausgeführt. Der Installer führt auf dem Ziel-Mac zusätzlich eine Syntaxprüfung aus;
diese ersetzt NICHT den vollständigen Test-/Build-Lauf.
