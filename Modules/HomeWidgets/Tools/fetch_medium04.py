#!/usr/bin/env python3
"""Fetch the three original user-selected Widgy resources at build time only.
Pin the exact file bytes and verify PNG dimensions. Never fetch at runtime."""
import hashlib
import pathlib
import struct
import sys
import urllib.request

assets = {
    "Info": ("lZnfUHLhLCVza8aa9JBbadBxeAZpuoKhic6h9qYc.png", 292, 96, "cb2771644d464cd876c1ffb9bb04f2ba8d67d6582be19122b7fbb7f76fa15ddf"),
    "Indicator": ("DfT8bXsgZZOoJNuoUGohDReiNEn1XI8ByqiW431D.png", 152, 716, "6cc474ff1aa1789c415e0ca6a452df8973a97a503b1bfc3f30a7f8c2ba82dbfe"),
    "Artwork": ("VCltL1bfYoLhC9xWIQaUk7Gqq6wB4Xss4TfL8QXU.png", 1200, 564, "12a7a8bf8af9e8884329d59155795e462275f9259ac8d8cf97e8a3517537ccbf"),
}
destination = pathlib.Path(sys.argv[1])
destination.mkdir(parents=True, exist_ok=True)
for name, (remote, w, h, digest) in assets.items():
    req = urllib.request.Request("https://widgy.fra1.digitaloceanspaces.com/images/" + remote,
                                 headers={"User-Agent": "ClearWidget personal asset build"})
    with urllib.request.urlopen(req, timeout=20) as response:
        raw = response.read(2_000_001)
    assert 0 < len(raw) <= 2_000_000
    assert raw[:8] == b"\x89PNG\r\n\x1a\n" and raw[12:16] == b"IHDR"
    assert struct.unpack(">II", raw[16:24]) == (w,h), name
    assert hashlib.sha256(raw).hexdigest() == digest, name
    (destination / ("Medium04-" + name + ".png")).write_bytes(raw)
    print(name, w, h, digest)
