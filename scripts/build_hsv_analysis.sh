#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
make
APP="$ROOT/build/StatBar.app"
python3 "$ROOT/scripts/stamp_table_build.py" "$ROOT" "$APP"
python3 - "$APP/Contents/Info.plist" <<'PY'
from pathlib import Path
import plistlib
import sys
path = Path(sys.argv[1])
data = plistlib.loads(path.read_bytes())
ats = data.setdefault("NSAppTransportSecurity", {})
if not isinstance(ats, dict):
    raise SystemExit("ABBRUCH: unerwartete NSAppTransportSecurity-Struktur")
ats["NSAllowsLocalNetworking"] = True
path.write_bytes(plistlib.dumps(data, sort_keys=False))
PY
/usr/bin/codesign --force --sign - --preserve-metadata=identifier,entitlements,flags "$APP"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP"
echo "HSV-/Ollama-Build fertig. Noch nicht installiert: $APP"
