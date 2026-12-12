#!/usr/bin/env python3
"""Private, fail-closed assembly of the unsigned Grimoire 1.0 IPA.
Only artwork/resources are transferred from the two approved prior IPAs.
Run locally: never commit the originals or the resulting IPA to Git.
"""
import argparse, hashlib, io, json, pathlib, plistlib, re, stat, subprocess, sys, tempfile, zipfile
from verify_integration import check_bundle, check_source

ROOT = pathlib.Path(__file__).resolve().parents[1]
WT = ROOT / "Modules/HomeWidgets/Tools"
APP = "Payload/Grimoire.app/"
CTRL = APP + "PlugIns/GrimoireControlsExtension.appex/"
WID = APP + "PlugIns/GrimoireWidgetsExtension.appex/"
OLD_APP = "Payload/ClearControl.app/"
OLD_CTRL = OLD_APP + "PlugIns/ClearControlExtension.appex/"
OLD_WAPP = "Payload/ClearWidget.app/"
OLD_WID = OLD_WAPP + "PlugIns/ClearWidgetExtension.appex/"
ALBUM = json.loads((WT / "album_resource_hashes.json").read_text())
KNOWN = {
    "Assets.car": "f8b9aa563c7565e16d4a65201c5aeff314d5099b4581551bf038b322d282a2e2",
    "Dosis-Bold.ttf": "dd3c44279a82d13cd08f1e7d3f4b3cfa9ea1c536b3f35882a0f6a6cee44e18f7",
    "VolteRounded-Bold.ttf": "b3d000f9cf04b72278c3194876de2abb62e302bd6d9acabacd936549c0a3e822",
    "CrystalMediumSurface.png": "c9413a543b4d037441b512455716553839c998f74c3acb68e8fba7098474ad4a",
    "CrystalSharedMedium.png": "65f90b15e75733426b31651459edaea9f821273ba127c4b9fcf6f7130c727a87",
    "CrystalSharedSmall.png": "7975b702b09cc2d6755c8af7c61ead252af6a1ae147d80da71a4051bb4aba88a",
    "Medium04-Artwork.png": "12a7a8bf8af9e8884329d59155795e462275f9259ac8d8cf97e8a3517537ccbf",
    "Medium04-Indicator.png": "6cc474ff1aa1789c415e0ca6a452df8973a97a503b1bfc3f30a7f8c2ba82dbfe",
    "Medium04-Info.png": "cb2771644d464cd876c1ffb9bb04f2ba8d67d6582be19122b7fbb7f76fa15ddf",
    "SmallInfoEventPlus.png": "fd49c7b6d218afcfb49fa6f50589cee188ebc7ec9a3a91a9917270fdadb9896a",
    "SmallInfoEventOne.png": "2f47a078a6d0ce5b28db9d44a444f55f1691d0a27d2e14853f9158b514083528",
}
HEADER_FILES = ("brand-frieren.png", "header-home.jpg", "header-controls.jpg",
                "header-grimoire.jpg", "header-help.jpg", "header-signature-crop.jpg")
ICONS = ("GrimoireNotificationIcon.png", "GrimoireNotificationIcon@2x.png", "GrimoireNotificationIcon@3x.png")
BRAND_SHA256 = "e111834b6cb139cabcf3c93a75168be602f9ff6374070613f4101b0e82e019a5"
def require(ok, msg):
    if not ok: raise ValueError(msg)
def digest(data): return hashlib.sha256(data).hexdigest()
def checked(z):
    names = set()
    total = 0
    for i in z.infolist():
        p = pathlib.PurePosixPath(i.filename)
        require(i.filename not in names and not p.is_absolute() and ".." not in p.parts
                and "\\" not in i.filename and not stat.S_ISLNK(i.external_attr >> 16),
                "Unsafe or duplicate ZIP entry: " + i.filename)
        require(i.file_size <= 150_000_000, "Oversized ZIP entry")
        total += i.file_size
        names.add(i.filename)
    require(total <= 350_000_000, "Oversized archive")
    return names
def open_candidate(path):
    z = zipfile.ZipFile(path)
    names = checked(z)
    if APP + "Info.plist" not in names:
        inner = [n for n in names if n.endswith(".zip") and "/" not in n]
        require(len(inner) == 1, "Expected one candidate ZIP")
        data = z.read(inner[0])
        z.close()
        z = zipfile.ZipFile(io.BytesIO(data))
        checked(z)
    return z
def read(z, name):
    require(name in z.namelist(), "Missing original resource: " + name)
    data = z.read(name)
    require(bool(data), "Empty resource: " + name)
    return data
def version(z, prefix, identifier, version, build):
    p = plistlib.loads(read(z,prefix+"Info.plist"))
    require((p.get("CFBundleIdentifier"),p.get("CFBundleShortVersionString"),p.get("CFBundleVersion")) ==
            (identifier,version,build), "Wrong original or candidate: "+prefix)
def flat(z, prefix):
    return {n[len(prefix):] for n in z.namelist() if n.startswith(prefix)
            and n[len(prefix):] and "/" not in n[len(prefix):]}
def assemble(candidate, grimoire, widgets, output):
    check_source()
    with open_candidate(candidate) as c, zipfile.ZipFile(grimoire) as g, zipfile.ZipFile(widgets) as w:
        checked(g); checked(w)
        version(g, OLD_APP, "com.clearcontrol.app", "0.6.13", "41")
        version(g, OLD_CTRL, "com.clearcontrol.app.controls", "0.6.13", "41")
        version(w, OLD_WAPP, "com.clearwidget.app", "0.5.43", "49")
        version(w, OLD_WID, "com.clearwidget.app.widget", "0.5.43", "49")
        version(c, APP, "com.grimoire.app", "1.0.0", "50")
        version(c, CTRL, "com.grimoire.app.controls", "1.0.0", "50")
        version(c, WID, "com.grimoire.app.widgets", "1.0.0", "50")
        require(not any("embedded.mobileprovision" in n or "_CodeSignature/" in n
                        for n in c.namelist()), "Candidate must be unsigned")
        replacements = {}
        for n in HEADER_FILES + ("Assets.car", "Grimoire_Manual_de_configuracion.pdf"):
            replacements[APP+n] = read(g,OLD_APP+n)
        appicons = {n for n in flat(g,OLD_APP) if re.fullmatch(r"(?:AppIcon|GrimoireIcon)[\w@.~+-]*\.png",n)}
        require(bool(appicons), "Missing original launcher icon")
        for n in appicons:
            replacements[APP+n] = read(g, OLD_APP+n)
        for n in flat(g,OLD_APP):
            if re.fullmatch(r"ui-[\w-]+\.png",n):
                replacements[APP+n] = read(g,OLD_APP+n)
        # Use the approved in-app mark, not the launcher artwork, in both extensions.
        from PIL import Image
        brand = replacements[APP+"brand-frieren.png"]
        require(digest(brand)==BRAND_SHA256, "Unexpected in-app brand image")
        notification_hashes = {}
        with Image.open(io.BytesIO(brand)) as original:
            require(original.size==(1254,1254), "Unexpected brand dimensions")
            original = original.convert("RGBA")
            for name,size in zip(ICONS,(60,120,180)):
                data=io.BytesIO()
                original.resize((size,size),Image.Resampling.LANCZOS).save(data,format="PNG")
                for prefix in (CTRL,WID):
                    replacements[prefix+name] = data.getvalue()
                    notification_hashes[prefix+name] = digest(data.getvalue())
        hello = json.loads(read(w,OLD_WID+"HelloIconManifest.json"))
        base = {"SmallInfoCalendar.png","SmallInfoEventPlus.png","SmallInfoEventOne.png"}
        weather = {n for n in ALBUM if n.endswith(".png")}
        expected = {m+"-"+n for m in ("HelloWhite","HelloGrimoire") for n in base|weather}
        require(set(hello)==expected, "Incorrect Hello icon inventory")
        hashes = {**ALBUM, **KNOWN, **hello}
        for n,h in hashes.items():
            data = read(w,OLD_WID+n)
            require(digest(data)==h, "Original hash mismatch: "+n)
            replacements[WID+n] = data
        for n in base|{"HelloIconManifest.json"}|{n for n in flat(w,OLD_WID) if re.fullmatch(r"SmallInfo(?:WeatherPastel-[\w-]+|Battery(?:Critical|Saving)?|Recharge)\.png",n)}:
            replacements[WID+n] = read(w,OLD_WID+n)
        # Check every control row and the app navigation icons against the
        # merged inventory. Original icons override regenerated versions.
        controls = json.loads((ROOT/"controls.json").read_text())
        icons = {"ui-"+item["off"]["asset"]+"-"+mode+".png"
                 for item in controls for mode in ("black","white")}
        icons |= {"ui-"+name+"-black.png" for name in (
            "paintpalette","slider_horizontal_3","square_grid_2x2","widget_catalog","signature",
            "questionmark_circle","arrow_clockwise","arrow_clockwise_circle",
            "stethoscope","gear","checkmark_circle","chevron_right","doc_text",
            "doc_on_doc","checkmark","bell_slash","person_badge_key","arrow_up_right",
            "bell","info_circle","trash","xmark","shield_checkered")}
        for name in icons:
            require(APP+name in replacements or APP+name in c.namelist(), "Missing Plumpy artwork: "+name)
        # Preserve original icon references, not the candidate fallback artwork.
        new_info = plistlib.loads(read(c, APP+"Info.plist"))
        old_info = plistlib.loads(read(g, OLD_APP+"Info.plist"))
        for key in ("CFBundleIcons", "CFBundleIcons~ipad", "CFBundleIconFiles", "CFBundleIconFile"):
            if key in old_info: new_info[key] = old_info[key]
            else: new_info.pop(key, None)
        replacements[APP+"Info.plist"] = plistlib.dumps(new_info, fmt=plistlib.FMT_BINARY)
        # Keep all newly compiled executables, metadata and control assets.
        # Validate exact inherited resources in a temporary folder, never in Git.
        with tempfile.TemporaryDirectory() as tmp:
            root=pathlib.Path(tmp)
            for n,data in replacements.items():
                if n.startswith(WID):
                    (root/n[len(WID):]).write_bytes(data)
            subprocess.run([sys.executable,str(WT/"audit_widget_catalog.py"),"--assets",tmp],check=True)
            # Check the bundle layout without unpacking arbitrary archive paths.
            app=root/"Grimoire.app"
            for prefix,loc,exe in ((APP,app,"Grimoire"),(CTRL,app/"PlugIns/GrimoireControlsExtension.appex","GrimoireControlsExtension"),(WID,app/"PlugIns/GrimoireWidgetsExtension.appex","GrimoireWidgetsExtension")):
                loc.mkdir(parents=True,exist_ok=True)
                for n in ("Info.plist",exe):
                    (loc/n).write_bytes(replacements.get(prefix+n, read(c,prefix+n)))
                require(prefix+"Metadata.appintents/extract.actionsdata" in c.namelist(), "Missing compiled shortcut metadata")
            check_bundle(app)
        require(not output.exists(),"Output already exists")
        pending=output.with_name(output.name+".partial")
        require(not pending.exists(),"Temporary output already exists")
        try:
            with zipfile.ZipFile(pending,"x",compression=zipfile.ZIP_DEFLATED) as out:
                for i in c.infolist():
                    data=replacements.pop(i.filename,None)
                    out.writestr(i,c.read(i) if data is None else data)
                for n,data in sorted(replacements.items()):
                    i=zipfile.ZipInfo(n)
                    i.create_system=3; i.external_attr=0o100644<<16
                    i.compress_type=zipfile.ZIP_DEFLATED
                    out.writestr(i,data)
            with zipfile.ZipFile(pending) as out:
                for name,expected in notification_hashes.items():
                    require(digest(out.read(name))==expected, "Notification icon mismatch: "+name)
                require(digest(out.read(APP+"brand-frieren.png"))==BRAND_SHA256,"In-app mark mismatch")
                for name in appicons:
                    require(out.read(APP+name)==read(g,OLD_APP+name), "Launcher icon changed: "+name)
                checked(out)
                require(out.testzip() is None,"ZIP CRC failure")
                for n,h in hashes.items():
                    require(digest(read(out,WID+n))==h,"Final resource mismatch: "+n)
                for prefix,exe in ((APP,"Grimoire"),(CTRL,"GrimoireControlsExtension"),(WID,"GrimoireWidgetsExtension")):
                    require((out.getinfo(prefix+exe).external_attr >> 16)&0o111,"Executable mode lost")
            pending.rename(output)
        finally:
            pending.unlink(missing_ok=True)
    print("Unsigned private IPA:",output,"SHA256:",digest(output.read_bytes()))
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate",type=pathlib.Path,required=True)
    p.add_argument("--grimoire-original",type=pathlib.Path,required=True)
    p.add_argument("--widgets-original",type=pathlib.Path,required=True)
    p.add_argument("--output",type=pathlib.Path,required=True)
    a=p.parse_args()
    require(a.output.suffix==".ipa","Expected .ipa output")
    assemble(a.candidate,a.grimoire_original,a.widgets_original,a.output)
