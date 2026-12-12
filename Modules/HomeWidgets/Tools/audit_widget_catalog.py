#!/usr/bin/env python3
"""Static catalog audit plus a fail-closed resource gate. Not an iOS runtime test."""
import argparse
import hashlib
from pathlib import Path
import re
import struct

ROOT = Path(__file__).resolve().parent.parent
widget = (ROOT / "Widget/GrimoireWidget.swift").read_text()
medium = (ROOT / "Widget/Medium04Widget.swift").read_text()
small = (ROOT / "Widget/SmallInfoWidget.swift").read_text()
hook = (ROOT / "Widget/GlassDescriptorHook.m").read_text()
# Exact catalog membership and ordering; no mixed-size or retired entries.
small_types = ["GrimoireWidget", "NativeGrimoireWidget", "CrystalSmallWidget",
               "DedicatedAlbumWidget", "AlbumGlassWidget", "AlbumGlassOvalWidget",
               "AlbumCrystalWidget", "AlbumCrystalOvalWidget"]
medium_types = ["GrimoireMediumWidget", "NativeGrimoireMediumWidget", "CrystalMediumWidget",
                "Medium04GrimoireWidget", "Medium04GlassWidget", "Medium04CrystalWidget"]
hello_types = ["SmallInfoColorWidget", "SmallInfoPastelWidget", "SmallInfoGlassWidget", "SmallInfoCrystalWidget"]
def registered(source, name):
    body = source.split("struct "+name+": WidgetBundle {", 1)[1].split("\n}", 1)[0]
    return re.findall(r"^        (\w+)\(\)(?:\.body)?$", body, re.M)
direct = registered(widget,"GrimoireWidgetsBundle")
surfaces = registered(widget,"SurfaceVariantsBundle")
assert direct == ["GrimoireWidget", "DedicatedAlbumWidget", "AlbumGlassWidget",
                  "AlbumGlassOvalWidget", "Medium04GrimoireWidget", "Medium04GlassWidget",
                  "NativeGrimoireWidget", "CrystalMediumWidget", "SurfaceVariantsBundle"]
assert surfaces == ["CrystalSmallWidget", "AlbumCrystalWidget", "AlbumCrystalOvalWidget",
                    "Medium04CrystalWidget", "GrimoireMediumWidget", "NativeGrimoireMediumWidget",
                    "SmallInfoBundle"]
assert registered(small,"SmallInfoBundle") == hello_types
assert sorted(direct[:-1] + surfaces[:-1]) == sorted(small_types + medium_types)
sources = widget + medium + small
kinds = re.findall(r'AppIntentConfiguration\(kind: "([^"]+)"',sources)
assert len(kinds) == len(set(kinds)) == 18, kinds
assert not any("Blur" in k or "Unified" in k for k in kinds)
assert ".supportedFamilies([.systemSmall, .systemMedium])" not in sources
assert ".blur" not in (ROOT/"Widget/WidgetSurface.swift").read_text()
assert "case .blur:" not in (ROOT/"Widget/WidgetAppearancePreference.swift").read_text()
for name, family in [(n,"systemSmall") for n in small_types+hello_types]+[(n,"systemMedium") for n in medium_types]:
    block = re.search(r"struct "+name+r": Widget \{([\s\S]*?)\n\}",sources).group(1)
    assert ".supportedFamilies([."+family+"])" in block, name
for name, finish in (("Color","color"),("Glass","liquid"),("Crystal","crystal"),("Pastel","pastel")):
    kind = "GrimoireWidgetSmallInfo"+name
    block = small.split("private struct SmallInfo"+name+"Widget: Widget {",1)[1].split("\n}\n",1)[0]
    assert 'AppIntentConfiguration(kind: "'+kind+'"' in block
    assert "SmallInfoView(entry: entry, finish: ."+finish+")" in block
for kind in ("GrimoireWidgetSmallInfoGlass", "GrimoireWidgetSmallInfoCrystal", "GrimoireWidgetMedium", "GrimoireWidgetNativeMedium"):
    assert '@"'+kind+'"' in hook
assert "GrimoireWidgetSmallInfoUnified" not in hook
assert "Text(.currentDate" in small
for parameter in ("showHello","japanese","pastelWeather","outer","inner","home","clock","calendar","event","weather"):
    assert f"var {parameter}:" in small and "\\.$"+parameter in small, parameter
assert "var style: InfoFinish" not in small
positions = [small.index("tap(config." + item) for item in
             ("home", "clock", "calendar", "event", "weather")]
assert positions == sorted(positions)
assert 'Medium04-Info' in small and 'AlbumWeatherGlyph.asset' in small
assert 'VolteRounded-Bold' in small and 'こんにちは' in small
assert 'ContainerRelativeShape()' in small
assert 'InfoBattery' not in small and 'SmallInfoBatteryPolicy' not in small
assert 'HelloCalendarSource.shared.read' in small
assert 'HelloEventPolicy.refresh' in small
assert 'config.showHello || config.japanese' in small
assert 'InfoTypography.font(23*s)' in small and 'InfoTypography.font(11.5*s)' in small
assert '.frame(width: 224*s, height: 193*s)' in small
for x in ('y: 116*s','y: 159*s','y: 202*s'):
    assert x in small
assert '"HelloGrimoire-" : "HelloWhite-"' in small
assert 'withTintColor' not in small
assert '.position(x: 130*s, y: 72*s)' in small
assert 'Clima no disponible' in small
parser = argparse.ArgumentParser()
parser.add_argument("--assets", type=Path)
args = parser.parse_args()
if args.assets:
    folder = args.assets
    font = folder / "VolteRounded-Bold.ttf"
    assert hashlib.sha256(font.read_bytes()).hexdigest() == "b3d000f9cf04b72278c3194876de2abb62e302bd6d9acabacd936549c0a3e822"
    for name in ("Calendar", "EventPlus", "EventOne"):
        path = folder / ("SmallInfo" + name + ".png")
        raw = path.read_bytes()
        assert len(raw) > 128 and raw[:8] == b"\x89PNG\r\n\x1a\n" and raw[12:16] == b"IHDR", path
        w, h = struct.unpack(">II", raw[16:24])
        assert w == h and w >= 72, path
    originals = sorted(folder.glob("AlbumWeather-*.png"))
    assert len(originals) == 22, ("Original weather count", len(originals))
    import json
    manifest = json.loads((folder / "HelloIconManifest.json").read_text())
    assert len(manifest) == 50
    for name, digest in manifest.items():
        assert hashlib.sha256((folder / name).read_bytes()).hexdigest() == digest, name
    # Reject the original calendar regression: the solid rectangle had no soft layer.
    from PIL import Image
    from collections import Counter
    for mode in ("White","Grimoire"):
        for name in ("SmallInfoCalendar","SmallInfoEventPlus","SmallInfoEventOne"):
            im = Image.open(folder / (f"Hello{mode}-{name}.png")).convert("RGBA")
            alpha = Counter(im.getchannel("A").getdata())
            assert alpha[89] > 100 and alpha[255] > 100, (mode,name)
        for name in ("cloud","clouds"):
            im = Image.open(folder / (f"Hello{mode}-AlbumWeather-{name}.png")).convert("RGBA")
            assert all(p[:3] == (255,255,255) for p in im.getdata() if p[3] > 0), (mode,name)
    print("Verified icon manifest, both Plumpy alpha layers, neutral clouds and original font.")
print("Catalog: 12 Small, 6 Medium; four Hello finishes, calendar, fixed geometry and tint verified.")
