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
bundle = widget.split("@main\nstruct GrimoireWidgetsBundle:", 1)[1]
for item in ("GrimoireWidget()", "DedicatedAlbumWidget()", "AlbumGlassWidget()",
             "AlbumGlassOvalWidget()", "Medium04GrimoireWidget()", "Medium04GlassWidget()",
             "Medium04BlurWidget()", "NativeGrimoireWidget()", "CrystalMediumWidget()",
             "SurfaceVariantsBundle().body"):
    assert bundle.splitlines().count('        ' + item) == 1, item
assert "SmallInfoBundle().body" in widget
for kind in ("GrimoireWidgetSmallInfoColor", "GrimoireWidgetSmallInfoGlass", "GrimoireWidgetSmallInfoCrystal", "GrimoireWidgetSmallInfoPastel", "GrimoireWidgetSmallInfoUnified"):
    assert small.count('"' + kind + '"') == 1, kind
for kind in ("GrimoireWidgetSmallInfoGlass", "GrimoireWidgetSmallInfoCrystal", "GrimoireWidgetSmallInfoUnified"):
    assert '@"' + kind + '"' in hook
assert "GrimoireWidgetCatalog" not in hook
for name, finish, kind in (("Color", "color", "GrimoireWidgetSmallInfoColor"),
                           ("Glass", "liquid", "GrimoireWidgetSmallInfoGlass"),
                           ("Crystal", "crystal", "GrimoireWidgetSmallInfoCrystal"),
                           ("Pastel", "pastel", "GrimoireWidgetSmallInfoPastel")):
    declaration = f"private struct SmallInfo{name}Widget: Widget {{"
    block = small.split(declaration, 1)[1].split("\n}\n", 1)[0]
    assert f'AppIntentConfiguration(kind: "{kind}"' in block, name
    assert f"SmallInfoView(entry: entry, finish: .{finish})" in block, name
    assert "var body: some WidgetConfiguration" in block and "let finish:" not in block
    assert small.splitlines().count(f"        SmallInfo{name}Widget()") == 1
assert "Text(.currentDate" in small
assert 'SmallInfoView(entry: entry, finish: entry.configuration.style, unified: true)' in small
assert small.splitlines().count("        SmallInfoUnifiedWidget()") == 1
for parameter in ("showHello", "japanese", "pastelWeather", "style", "outer", "inner", "home", "clock", "calendar", "event", "weather"):
    assert f"var {parameter}:" in small and "\\.$" + parameter in small, parameter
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
print("Legacy registry, separate Hello finishes, calendar selection, fixed geometry and global tint verified.")
