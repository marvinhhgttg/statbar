#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/build/StatBar.app"
TARGET="/Applications/StatBar.app"
BACKUP="$HOME/StatBar-App-Backups/$(date +%Y%m%d-%H%M%S)-Matchday-$$"
if [ ! -d "$SOURCE" ]; then echo "ABBRUCH: Zuerst den neuen Build erstellen."; exit 1; fi
/usr/bin/codesign --verify --deep --strict "$SOURCE"
if /usr/bin/pgrep -x StatBar >/dev/null; then
    echo "ABBRUCH: StatBar läuft noch. Über das App-Menü beenden und erneut ausführen."
    exit 1
fi
mkdir -p "$BACKUP"
/usr/bin/ditto "$SOURCE" "$BACKUP/StatBar-neu.app"
/usr/bin/codesign --verify --deep --strict "$BACKUP/StatBar-neu.app"
if [ -e "$TARGET" ]; then /bin/mv "$TARGET" "$BACKUP/StatBar-bisher.app"; fi
if ! /bin/mv "$BACKUP/StatBar-neu.app" "$TARGET"; then
    if [ -d "$BACKUP/StatBar-bisher.app" ] && [ ! -e "$TARGET" ]; then /bin/mv "$BACKUP/StatBar-bisher.app" "$TARGET"; fi
    echo "ABBRUCH: Installation fehlgeschlagen. Sicherung: $BACKUP"
    exit 1
fi
if ! /usr/bin/codesign --verify --deep --strict --verbose=2 "$TARGET"; then
    /bin/mv "$TARGET" "$BACKUP/StatBar-Signaturfehler.app"
    if [ -d "$BACKUP/StatBar-bisher.app" ]; then /bin/mv "$BACKUP/StatBar-bisher.app" "$TARGET"; fi
    echo "ABBRUCH: Signaturfehler; bisherige App soweit vorhanden wiederhergestellt."
    exit 1
fi
/usr/bin/open "$TARGET"
echo "StatBar gestartet. Sicherung: $BACKUP"
