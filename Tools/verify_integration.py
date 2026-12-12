#!/usr/bin/env python3
"""Fail closed on mismatched catalogs, identities, resources or target boundaries."""
import argparse, json, pathlib, plistlib, re, subprocess
ROOT=pathlib.Path(__file__).resolve().parents[1]
def read(path): return (ROOT/path).read_text()
def check_source():
    catalog=json.loads(read("controls.json"))
    ids=[item["id"] for item in catalog]
    assert len(ids)==29 and len(ids)==len(set(ids))
    registry=read("Shared/ControlCatalog.swift")
    assert set(re.findall(r'\.init\(id: "([^"]+)"',registry))==set(ids)
    for item in catalog:
        assert (ROOT/item["off"]["file"]).is_file()
        for state in ("on","off","charging"):
            if item.get(state):
                assert (ROOT/item[state]["file"]).is_file(),item["id"]
    control=read("Widget/ConnectivityControls.swift")
    assert set(re.findall(r'(?:NativeToggle|NativeButton|RefreshControl)\(id: "([^"]+)"\)',control))==set(ids)
    project=read("project.yml")
    for identifier in ("com.grimoire.app","com.grimoire.app.controls","com.grimoire.app.widgets"):
        assert "PRODUCT_BUNDLE_IDENTIFIER: "+identifier+"\n" in project
    assert "libgrimoire_signing.a" in project
    assert "GrimoireControlsExtension.appex" in read("App/GrimoireSigning.swift")
    assert "GrimoireWidgetsExtension.appex" in read("App/GrimoireSigning.swift")
    assert "REQUIRED_PROFILE_COUNT: usize = 3" in read("Signing/lib.rs")
    intent=read("App/GrimoireSigningIntent.swift")
    assert "RenewGrimoireSigningIntent" in intent
    assert 'identifier = "grimoire.signing.result.latest"' in intent
    assert "await RenewalResultNotification.publish(success: success" in intent
    assert 'id: "renovar_firma", name: "Renovar firma"' in registry
    assert re.search(r'id: "renovar_firma"[^\n]+isToggle: false', registry)
    assert 'NativeButton(id: "renovar_firma")' in control
    assert "GlobalStateStore.run(" not in read("App/GrimoireDiagnosticView.swift")
    assert "renovar_firma" in registry
    assert "GrimoirePermissionsPanel()" in read("App/GrimoireApp.swift")
    assert "GrimoireActionLabel(" in read("App/GrimoirePermissionsPanel.swift")
    assert ".borderedProminent" not in read("App/GrimoirePermissionsPanel.swift")
    assert "for _ in 0..2" in read("Signing/login_once.rs")
    assert "challenge>3" in read("Signing/setup.rs")
    assert "authentication_stopped" not in read("Signing/setup.rs")
    assert "Emparejamiento conservado" in read("App/GrimoireSigningSetup.swift")
    assert "requestAuthorization" not in read("Modules/HomeWidgets/App/GrimoireWidgetsPage.swift")
    assert "ShortcutBridge.receiptReport()" in read("App/GrimoireDiagnosticView.swift")
    assert "BRAND_SHA256" in read("Tools/package_grimoire.py")
    assert "notification_hashes" in read("Tools/package_grimoire.py")
    assert "response.result.profilesVerified == true" in read("App/GrimoireSigning.swift")
    assert '"profilesVerified":true' in read("Signing/lib.rs")
    assert '"profilesVerified":false' in read("Signing/lib.rs")
    assert 'if setting == "renovar_firma"' in read("Shared/ConnectivityIntent.swift")
    widget_page=read("Modules/HomeWidgets/App/GrimoireWidgetsPage.swift")
    assert "WidgetAppearancePanel()" not in widget_page and "Form {" not in widget_page
    assert "WidgetCatalogPreview(kind: kind)" in widget_page and ".allowsHitTesting(false)" in widget_page
    widget_sources="".join(read("Modules/HomeWidgets/Widget/"+p) for p in ("GrimoireWidget.swift","Medium04Widget.swift","SmallInfoWidget.swift"))
    names=dict(re.findall(r'AppIntentConfiguration\(kind: "([^"]+)"[\s\S]*?\.configurationDisplayName\("([^"]+)"\)',widget_sources))
    assert len(names)==18 and len(set(names.values()))==18
    kinds=dict(re.findall(r'case (\w+) = "(GrimoireWidget[^"]*)"',widget_page))
    labels=dict(re.findall(r'case \.(\w+): return "([^"]+)"',widget_page))
    assert {v:labels[k] for k,v in kinds.items()}==names
    assert "widget.catalog" in read("App/GrimoireApp.swift")
    for base in ("App","Shared","Widget","Modules/HomeWidgets/App","Modules/HomeWidgets/Widget"):
        for path in (ROOT/base).rglob("*.swift"):
            assert not re.search(r"clearwidget|clearsign|clearcontrol",path.read_text(),re.I), path
    assert not re.search(r"clearwidget|clearsign|clearcontrol",project,re.I)
    assert "struct SelectWidgetAppearance:" not in read("Modules/HomeWidgets/Widget/WidgetAppearancePreference.swift")
    assert "LegacyManualPDF" not in read("App/GrimoireManualView.swift")
    assert "GrimoireImportAppleWeatherIntent" in read("Modules/HomeWidgets/App/AppleWeatherIntent.swift")
    assert "ui-widget_catalog-" in read("Tools/ui_icons.py")
    subprocess.run(["python3",str(ROOT/"Modules/HomeWidgets/Tools/audit_widget_catalog.py")],check=True)
    print("Source catalogs and integration contracts verified.")
def check_bundle(app):
    expected={"Grimoire": "com.grimoire.app", "GrimoireControlsExtension": "com.grimoire.app.controls", "GrimoireWidgetsExtension": "com.grimoire.app.widgets"}
    assert {p.stem for p in (app/"PlugIns").glob("*.appex")}==set(expected)-{"Grimoire"}
    for name,identifier in expected.items():
        bundle=app if name=="Grimoire" else app/"PlugIns"/(name+".appex")
        info=plistlib.loads((bundle/"Info.plist").read_bytes())
        assert info["CFBundleIdentifier"]==identifier
        assert info["CFBundleName"]=="Grimoire"
        assert info["CFBundleShortVersionString"]=="1.0.0" and info["CFBundleVersion"]=="51"
        assert info["CFBundleExecutable"]==name
        assert (bundle/name).is_file()
        if name!="Grimoire":
            assert info["NSExtension"]["NSExtensionPointIdentifier"]=="com.apple.widgetkit-extension"
            assert info["CFBundleDisplayName"]=="Grimoire"
        else:
            assert info["CFBundleDisplayName"]=="\u2800"
    print("Three unsigned bundle identities and executable inventory verified.")
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--bundle",type=pathlib.Path);args=p.parse_args()
    check_source()
    if args.bundle:check_bundle(args.bundle)
