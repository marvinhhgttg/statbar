#!/usr/bin/env python3
from datetime import datetime, timezone
from pathlib import Path
import hashlib
import plistlib
import sys

root = Path(sys.argv[1]).resolve()
app = Path(sys.argv[2]).resolve()
plist = app / "Contents/Info.plist"
if not plist.is_file():
    raise SystemExit("ABBRUCH: App-Info.plist fehlt")
paths = [root / "Package.swift"]
paths += sorted((root / "Sources").rglob("*.swift"))
paths += sorted((root / "scripts").glob("*.sh"))
paths += sorted((root / "scripts").glob("*.py"))
hash_value = hashlib.sha256()
for path in paths:
    if path.is_file():
        hash_value.update(str(path.relative_to(root)).encode("utf-8") + b"\0")
        hash_value.update(path.read_bytes() + b"\0")
data = plistlib.loads(plist.read_bytes())
data["StatBarSourceFingerprint"] = hash_value.hexdigest()
data["StatBarBuiltAt"] = datetime.now(timezone.utc).isoformat(timespec="seconds")
data["StatBarFeatureSet"] = "tables-experience-v2"
plist.write_bytes(plistlib.dumps(data, sort_keys=False))
print("Build-Kennung:", data["StatBarSourceFingerprint"][:12], data["StatBarBuiltAt"])
