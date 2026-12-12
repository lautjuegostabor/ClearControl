#!/usr/bin/env python3
import json, pathlib, sys, plistlib
host, widget = map(pathlib.Path, sys.argv[1:3])
ids = {"GrimoireImportWeatherJSONIntent", "GrimoireImportActivityIntent", "GrimoireInspectWidgetDataIntent", "GrimoireWidgetChargingEventIntent"}
target = [{'extensionPointIdentifier':'com.apple.widgetkit-extension','type':3}]

# All user-facing intent identifiers must belong to this application.
retired = set(["AppleWeatherUpdateIntent","NativeAppleWeatherIntent","ActivityUpdateIntent","HelloBatteryEventIntent","GrimoireWidgetStatusIntent","ConnectivityIntent","CompleteConnectivityIntent","RefreshBatteryControlIntent","SetBatteryChargingIntent","RefreshSystemStatesIntent","RecordExternalStatesIntent","RecordDoNotDisturbChange","NativeToggleIntent","ClearSignPreventiveIntent","ClearWidgetStatusIntent"])
def check_identity(directory, expected_bundle):
    info=plistlib.loads((directory/"Info.plist").read_bytes())
    assert info["CFBundleIdentifier"]==expected_bundle
    assert info["CFBundleName"]=="Grimoire"
    folder=directory/"Metadata.appintents"
    for path in folder.rglob("*"):
        if path.is_file() and path.suffix in (".json",".yaml",".actionsdata",".strings",".plist"):
            data=path.read_bytes().lower()
            assert not any(x in data for x in (b"clearwidget",b"clearsign",b"clearcontrol")), path
    actions=json.loads((folder/"extract.actionsdata").read_bytes())["actions"]
    assert not retired & actions.keys(), retired & actions.keys()
    for name,action in actions.items():
        qualified=action.get("fullyQualifiedTypeName","")
        assert not qualified or qualified.startswith(info["CFBundleExecutable"]+"."),(name,qualified)
    return actions

check_identity(host,"com.grimoire.app")
check_identity(widget,"com.grimoire.app.widgets")
for directory, is_host in [(host, True), (widget, False)]:
    info = plistlib.loads((directory / 'Info.plist').read_bytes())
    assert info['CFBundleName'] == 'Grimoire'
    metadata = json.loads((directory / 'Metadata.appintents/extract.actionsdata').read_bytes())
    actions = metadata['actions']
    assert ids | {"GrimoireImportAppleWeatherIntent"} <= actions.keys(), ('Missing external actions',directory)
    for name in ids | {"GrimoireImportAppleWeatherIntent"}:
        a = actions[name]
        assert a.get('isDiscoverable') is True and a.get('allowedTargets') == target, (name,a.get('allowedTargets'))
    native = actions['GrimoireImportAppleWeatherIntent']
    # The compiler must emit every declared field in both targets.
    serialized = json.dumps(native, ensure_ascii=False)
    for param in ('location','currentTemperature','currentCondition','hourlyDates','hourlyTemperatures','hourlyConditions','todayLow','tomorrowHigh'):
        assert param in serialized, ('Missing native field',directory,param)
    auto = {a['actionIdentifier'] for a in metadata.get('autoShortcuts', [])}
    if is_host:
        assert ids <= auto, 'Missing host AppShortcuts'
        # Preview views must not register real home-widget configurations or tap intents.
        preview_only = {'ClearConfiguration','Medium04Configuration','SmallInfoConfiguration','AlbumWidgetConfiguration','AlbumGlassConfiguration','SelectPage','StayOnWidget','StayOnGlassSmall','AdvanceSmall21'}
        assert not preview_only & actions.keys(), ('Unexpected widget intents in host', preview_only & actions.keys())
        assert 'RenewGrimoireSigningIntent' in actions, 'Missing host-only signing action'
        root=(directory/'Metadata.appintents/root.ssu.yaml').read_text()
        assert root.splitlines().count('    bundleIdentifier: '+info['CFBundleIdentifier'])==1
    else:
        if True:
            hello = actions["SmallInfoConfiguration"]
            params = {p["name"]:p for p in hello["parameters"]}
            expected = {"showHello","japanese","pastelWeather","outer","inner","home","clock","calendar","event","weather"}
            assert set(params) == expected, ("Hello configuration parameters", set(params))
            for key in ("home","clock","calendar","event","weather"):
                p = params[key]
                assert p["isOptional"] is True, key
                entity = p["valueType"]["entity"]["wrapper"]["system"]
                assert entity["contentTypeIdentifier"] == "com.apple.appintents.SystemShortcut", key
            print("Hello configuration and all five native SystemShortcut parameters emitted")
        assert not ids & auto, 'Duplicate shortcut provider'
        assert 'RenewGrimoireSigningIntent' not in actions, 'Signing action leaked into widget'
        assert actions['AdvanceSmall21'].get('allowedTargets') == target
        assert actions['AdvanceSmall21'].get('isDiscoverable') is True
        assert 'SelectPage' in actions
print('Host registration, identical external action targets, widget navigation, original identifier verified. Runtime routing still requires device validation.')
if len(sys.argv)>3:
    controls=pathlib.Path(sys.argv[3])
    control_actions=check_identity(controls,"com.grimoire.app.controls")
    expected_controls={"GrimoireCompleteControlIntent","GrimoireReloadBatteryControlIntent","GrimoireSetChargingIntent","GrimoireRefreshSystemStatesIntent","GrimoireRecordExternalStatesIntent","GrimoireRecordFocusChangeIntent"}
    assert expected_controls <= control_actions.keys() and expected_controls <= check_identity(host,"com.grimoire.app").keys()
    assert 'RenewGrimoireSigningIntent' not in control_actions
    assert not (ids | {'GrimoireImportAppleWeatherIntent'}) & control_actions.keys(), 'Home widget actions leaked into controls'
