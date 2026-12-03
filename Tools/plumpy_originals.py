"""Build vector PDF glyphs with true alpha from the existing SVG paths."""
import json
import pathlib
import subprocess
import tempfile
import xml.etree.ElementTree as ET

root = pathlib.Path(__file__).resolve().parents[1]
source = root / "Artwork" / "cc_wifi_plumpy_black.svg"
ns = "{http://www.w3.org/2000/svg}"
paths = ET.parse(source).getroot().findall(ns + "path")
assert len(paths) == 3
assets = root / "Widget" / "Symbols.xcassets"
variants = {
    "PlumpyOriginalBlack": ("#000000", (1, 0.34902, 1)),
    "PlumpyOriginalWhite": ("#ffffff", (1, 0.34902, 1)),
    "PlumpyOriginalActiveBlack": ("#000000", (0.75, 0.34902, 0.75)),
}
for name, (color, alpha) in variants.items():
    # 32pt at native scale, with vector geometry independent of device scale.
    svg = ET.Element("svg", xmlns="http://www.w3.org/2000/svg", width="32", height="32", viewBox="0 0 96 96")
    for path, opacity in zip(paths, alpha):
        ET.SubElement(svg, "path", {"d": path.attrib["d"], "fill": color, "fill-opacity": str(opacity)})
    folder = assets / (name + ".imageset")
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        src = pathlib.Path(tmp) / (name + ".svg")
        ET.ElementTree(svg).write(src, encoding="utf-8", xml_declaration=True)
        dest = folder / (name + ".pdf")
        subprocess.run(["swiftdraw", str(src), "--format", "pdf", "--output", str(dest)], check=True)
        assert dest.read_bytes().startswith(b"%PDF-")
    (folder / "Contents.json").write_text(json.dumps({
        "info": {"author": "xcode", "version": 1},
        "images": [{"filename": name + ".pdf", "idiom": "universal"}],
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "original"}
    }))
