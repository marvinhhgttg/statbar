# StatBar Build 20: gemeinsame aktuelle HSV-Bewertung

Beide aktuellen Ansichten lesen denselben HSVFanCenter-Stand. Der Spieltagscheck hat keinen eigenen Providerabruf mehr.
Beide benutzen SBHSVUnifiedLiveLogic fuer alle drei Einzelausgaenge, Texte, Farben und Werte.
Gemeinsames Ziel aus HSVFanCenter: Absichern = Zielabstand, Punkterang, HSV-Punkte; Nach oben = Punkterang, Zielabstand, HSV-Punkte.
Kein heimliches Zusatzkriterium Abstand 17/18; diese Plaetze koennen ausdruecklich als Vergleichsziel gewaehlt werden.
Je Einzelvergleich bleibt die restliche Live-Basis fest. Bereits gemeldeter Beitrag wird ersetzt, nicht doppelt addiert.
Der Wunschpaket-Vergleich bleibt separat und neutral beschriftet; seine Gegenrechnungen sind ausdruecklich Zusatzdetails.
Live/Wunsch-Gesamttabelle und Bestfalloptimierung unveraendert. Groessere Bereiche aus Build 19 bleiben erhalten.
Archivierte Berichte und deren damalige Auswertung bleiben unveraendert.
Der aktuelle Spieltagscheck ist weiterhin HSV-Maenner; bei anderer Mannschaftsauswahl wird er pausiert, nicht umgedeutet.
16 neue native Tests, insbesondere gleicher Datenstand/Ziel, Rangverluste, Vergleichsplatz 17, kein Doppelzaehlen und keine 0:0-Annahme.
Keine automatische Installation, kein Merge nach main, kein Release. UI erst auf dem Mac pruefen.

Basis: 43db122b4d785139a7a719b511eca9f0552e3f1c
Branch: snapshot/build20-r1-hsv-bewertung-einheitlich-20261205

R1: Existing Build-10 source test now requires the shared live evaluator, its evaluation type and its precise reason call, and rejects the obsolete Build-9 current-view route. Season formatting and all transparency assertions remain. No football logic or test skipping changes.
