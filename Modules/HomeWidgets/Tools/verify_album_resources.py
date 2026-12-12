#!/usr/bin/env python3
"""Restore or validate the exact original Album resources. No substitutes."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

PREFIX = "Payload/ClearWidget.app/PlugIns/ClearWidgetExtension.appex/"
MANIFEST = json.loads(Path(__file__).with_name("album_resource_hashes.json").read_text())
def verify(data, name):
    if hashlib.sha256(data).hexdigest() != MANIFEST[name]:
        raise SystemExit(f"Album resource hash mismatch: {name}")
    return data

def main():
    p = argparse.ArgumentParser()
    p.add_argument("target", type=Path, help="Widget extension directory or packaged IPA")
    p.add_argument("--reference", type=Path, help="Previously verified IPA containing all 23 resources")
    a = p.parse_args()
    if a.reference:
        if not a.target.is_dir():
            raise SystemExit("Restore only into an unpacked extension directory")
        with zipfile.ZipFile(a.reference) as z:
            restored = {}
            for name in MANIFEST:
                entry = PREFIX + name
                if z.namelist().count(entry) != 1:
                    raise SystemExit(f"Missing or duplicate reference resource: {name}")
                restored[name] = verify(z.read(entry), name)
        for name, data in restored.items():
            (a.target / name).write_bytes(data)
    if a.target.is_dir():
        for name in MANIFEST:
            f = a.target / name
            if not f.is_file():
                raise SystemExit(f"Missing Album resource: {name}. Supply the verified reference IPA.")
            verify(f.read_bytes(), name)
    else:
        with zipfile.ZipFile(a.target) as z:
            for name in MANIFEST:
                entry = PREFIX + name
                if z.namelist().count(entry) != 1:
                    raise SystemExit(f"Missing or duplicate packaged Album resource: {name}")
                verify(z.read(entry), name)
    print(f"Verified {len(MANIFEST)} exact Album resources.")

if __name__ == "__main__":
    main()
