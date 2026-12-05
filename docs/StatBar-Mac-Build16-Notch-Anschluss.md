# StatBar macOS Build 16: durchgehender Notch-Hintergrund

Ausgangsstand: Build 15. Die Titelleisten- und Fensterkorrekturen bleiben erhalten.

## Umsetzung
Ein zusaetzliches rein dekoratives NSPanel verbindet die beiden schwarzen Anzeigen.
Sein Rechteck reicht vom inneren Rand der linken bis zum inneren Rand der rechten Anzeige,
mit einem physischen Pixel Ueberdeckung je Anschluss gegen Renderfugen.
Es bleibt exakt im bisherigen oberen Notch-/Menueleistenband. Unterhalb dieses Bands wird nichts gezeichnet.
Das kann auch den kleinen Streifen unter der physischen Kamera innerhalb dieses Bands schwarz fuellen;
die exakte Hardwarekontur wird nicht mit einer geratenen Bildschirmmaske nachgebaut.
Die physische Kamera verdeckt weiterhin den zentralen Teil.

Wappen, Text, Zahlen, Inhaltsbreiten und Klickflaechen bleiben unveraendert in den sicheren Seitenbereichen.
Der Regler heisst jetzt Inhaltsabstand und veraendert nur diese Inhaltspositionen.
Die Verbindung bleibt auch bei groesserem Inhaltsabstand schwarz.
Das Verbindungspanel ist schwarz und deckend, schattenlos, nicht fokussierbar und ignoriert Mausereignisse.
Es wird mit den Seitenanzeigen ausgeblendet: unter anderem bei fehlender Notch, unsichtbarer Menueleiste,
Standby, ausgeschalteter Anzeige und Ausblenden fuer diese Sitzung.
Die Notch-Panels lassen ihre zuvor validierte Bildschirmposition nicht durch AppKit verschieben.
Andere Fensterklassen werden nicht veraendert.

## Tests und Grenzen
Acht neue Tests: lueckenlose Verbindung, Inhaltsabstaende 0 bis 24, Pixelskalen 1/2/3,
negative Bildschirmkoordinaten, kurzes Band, ungueltige Skalen/Geometrie und natives Panelverhalten.
Alle bestehenden Tests bleiben erhalten; Widget-/iOS-Code, Datenlogik und Schriften werden nicht geaendert.
Native Tests, Build, Signatur-, Intent- und Archivpruefung laufen auf dem Mac vor dem Git-Upload.
Ein erfolgreicher Build bestaetigt noch nicht die Darstellung auf dem eingebauten Bildschirm.
Kein automatisches Installieren, kein Merge nach main, kein Release.

Ausgangscommit: `b9bd3a8c256502412131ea533e36ece4f483c35e`.
Neuer Branch: `snapshot/build16-notch-anschluss-20261205`.
