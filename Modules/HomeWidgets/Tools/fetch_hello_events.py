#!/usr/bin/env python3
"""Download the exact user-selected free Plumpy PNGs. Fail closed on missing assets."""
import hashlib, io, pathlib, sys, urllib.request
from PIL import Image
folder = pathlib.Path(sys.argv[1])
for slug, name in (("calendar-plus","EventPlus"),("pay-date","EventOne")):
    url = "https://img.icons8.com/plumpy/96/" + slug + ".png"
    request = urllib.request.Request(url,headers={"User-Agent":"ClearWidget personal icon build"})
    with urllib.request.urlopen(request, timeout=25) as response:
        raw = response.read(100_001)
    assert 100 < len(raw) <= 100_000 and raw.startswith(b"\x89PNG\r\n\x1a\n"), slug
    image = Image.open(io.BytesIO(raw)).convert("RGBA")
    assert image.size == (96,96), slug
    alpha = image.getchannel("A")
    assert alpha.getextrema() == (0,255), slug
    assert len(set(alpha.getdata())) > 2, slug
    # Raw icon pixels remain intact. UIKit tints by alpha at render time.
    (folder / ("SmallInfo" + name + ".png")).write_bytes(raw)
    print(slug, hashlib.sha256(raw).hexdigest())
