# StatBar: OpenLigaDB migration v1

Dieser Patch wird lokal auf eine bestehende StatBar-Arbeitskopie angewandt.
Er führt keine GitHub-Schreibaktionen aus und installiert keine App automatisch.
Entwickelt für den besprochenen Fork-Stand a27511b plus lokale Klammer-/Sheffield-Patches.

## Anwenden

1. ZIP entpacken, Terminal in diesem entpackten Ordner öffnen.
2. Vorschau:
   python3 apply_openligadb.py "$HOME/Developer/statbar-bundesliga-20261129-084253"
3. Anwenden (alle Anker müssen stimmen; Swift-Syntaxprüfung erfolgt vor dem Schreiben):
   python3 apply_openligadb.py "$HOME/Developer/statbar-bundesliga-20261129-084253" --apply
4. In der Arbeitskopie:
   swift test
   make
5. Nur bei erfolgreichem Build und Signaturprüfung die App in Programme ersetzen.

Vor dem Schreiben werden alle betroffenen Originaldateien in .openligadb-backups gesichert.
Ein erneutes Anwenden ist absichtlich gesperrt. Bei Fehlern nichts mit git reset --hard löschen.
Die beigefügten Swift-Tests müssen auf einem Mac mit passender Xcode-Version ausgeführt werden.
Hier wurde kein erfolgreicher macOS-Build behauptet.

## Implementiert

- Aktive öffentliche APIService-Einstiegspunkte delegieren ausschließlich an OpenLigaDBProvider.
- Alter privater ESPN-Netzwerkpfad wirft unsupportedURL; alte reine Decoder bleiben für Offline-Tests erhalten.
- 1. und 2. Bundesliga; andere Wettbewerbe werden nicht als verfügbar vorgetäuscht.
- UI-Liga-IDs ger.1/ger.2 bleiben als lokale Kennungen erhalten; Endpunkte verwenden bl1/bl2.
- Eigener persistenter Cache, eigene Spiel-IDs oldb:<ID>, OpenLigaDB-Team-IDs.
- Saisonspielplan stündlich; an zeitnahen Spieltagen Änderungsprüfung frühestens alle 60 Sekunden.
- Vollständiger Spieltag nur bei Änderung, oder als gedrosselter Ersatz wenn Änderungsprüfung scheitert.
- Globaler Mindestabstand 1,5 Sekunden für API-Aufrufe; Retry-After bei HTTP 429 berücksichtigt.
- Bei Abruffehlern gespeicherte Daten mit entsprechendem Detailhinweis.
- Tabellen, Vereinsseiten, Torereignisse, Quellenstand.
- Kein erfundener Live-Status: Anstoßzeit allein erzeugt unknown; übermittelter Zwischenstand reported.
- Spielstände werden auch ohne bestätigten Live-Status in Menü und Liste angezeigt; keine laufende Uhr erfunden.
- Exakter Namensabgleich mit expliziten Aliasnamen statt generischem FC/SV/Borussia-Wortvergleich.
- Vereinsliste: 36 Startnamen plus zur Laufzeit gelieferte Namen/Wappen; HSV wird auch mit HSV gefunden.
- Logos ausschließlich über HTTPS-URLs aus dem Katalog; ESPN-URLs und abgeleitete ESPN-Fallbacks gesperrt.
- Quellenhinweis im Popup und Spieldetail; externe Wappenrechte sind separat zu beachten.
- Upstream-Autoupdate und dessen Menüaktion deaktiviert, um den lokalen Fork nicht zu überschreiben.

## Einschränkungen

OpenLigaDB ist eine Community-Datenbank. Aktualität, Vollständigkeit und Live-Pflege sind nicht zugesichert.
Kein bestätigter Spielbeginn, keine laufende Spielminute, keine Aufstellungen/Karten/xG/Wettquoten erfunden.
Torbenachrichtigungen heißen deshalb Spielstand aktualisiert; Anstoßbenachrichtigungen können ohne Statussignal
nicht verlässlich erzeugt werden. Fehlende Abschlussmeldung bleibt Status offen, nicht automatisch final.
Eine Finalmeldung ohne Ergebnisdaten wird als Status offen dargestellt, nicht als erfundenes 0:0.
Wappen können SVG-Dateien sein; falls der vorhandene Renderer sie nicht darstellt, erscheint ein Monogramm.
Sheffield Wednesday, Kuressaare und Breidablik sind nicht angebunden.
Der Startkatalog ist eine Momentaufnahme; zur nächsten Saison können alte Namen darin verbleiben.
Bereits vorhandene nicht unterstützte Favoriten werden nicht stillschweigend gelöscht.
Vor der Umstellung gewählte manuelle Pins gehören zum alten Provider; ggf. neu pinnen.

## Datenquelle und Lizenz

Daten: OpenLigaDB, https://www.openligadb.de/
API: https://api.openligadb.de/
Datenlizenz laut Anbieter: https://www.openligadb.de/lizenz
ODbL 1.0: https://opendatacommons.org/licenses/odbl/1-0/
Die OpenLigaDB-Daten werden für die Darstellung in StatBar normalisiert und lokal zwischengespeichert.
Die Lizenz der Vereinswappen ist nicht durch die Datenlizenz pauschal mit abgedeckt.
Der Swift-Quellcode dieses Patches kann unter der MIT-Lizenz des StatBar-Projekts verwendet werden.
