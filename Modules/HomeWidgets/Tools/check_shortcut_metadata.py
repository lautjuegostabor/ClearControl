#!/usr/bin/env python3
import json, pathlib, sys, plistlib
host, widget = map(pathlib.Path, sys.argv[1:3])
ids = {"AppleWeatherUpdateIntent", "ActivityUpdateIntent", "ClearWidgetStatusIntent", "HelloBatteryEventIntent"}
target = [{'extensionPointIdentifier':'com.apple.widgetkit-extension','type':3}]
for directory, is_host in [(host, True), (widget, False)]:
    info = plistlib.loads((directory / 'Info.plist').read_bytes())
    assert info['CFBundleDisplayName'] == '\u2800'
    metadata = json.loads((directory / 'Metadata.appintents/extract.actionsdata').read_bytes())
    actions = metadata['actions']
    assert ids | {"NativeAppleWeatherIntent"} <= actions.keys(), ('Missing external actions',directory)
    for name in ids | {"NativeAppleWeatherIntent"}:
        a = actions[name]
        assert a.get('isDiscoverable') is True and a.get('allowedTargets') == target, (name,a.get('allowedTargets'))
    native = actions['NativeAppleWeatherIntent']
    # The compiler must emit every declared field in both targets.
    serialized = json.dumps(native, ensure_ascii=False)
    for param in ('location','currentTemperature','currentCondition','hourlyDates','hourlyTemperatures','hourlyConditions','todayLow','tomorrowHigh'):
        assert param in serialized, ('Missing native field',directory,param)
    auto = {a['actionIdentifier'] for a in metadata.get('autoShortcuts', [])}
    if is_host:
        assert ids | {'ClearSignPreventiveIntent'} <= auto, 'Missing host AppShortcuts'
        assert 'ClearSignPreventiveIntent' in actions
        root=(directory/'Metadata.appintents/root.ssu.yaml').read_text()
        assert root.splitlines().count('    bundleIdentifier: '+info['CFBundleIdentifier'])==1
    else:
        if info.get("CFBundleVersion") == "49":
            hello = actions["SmallInfoConfiguration"]
            params = {p["name"]:p for p in hello["parameters"]}
            expected = {"showHello","japanese","pastelWeather","style","outer","inner","home","clock","calendar","event","weather"}
            assert set(params) == expected, ("Hello configuration parameters", set(params))
            for key in ("home","clock","calendar","event","weather"):
                p = params[key]
                assert p["isOptional"] is True, key
                entity = p["valueType"]["entity"]["wrapper"]["system"]
                assert entity["contentTypeIdentifier"] == "com.apple.appintents.SystemShortcut", key
            print("Hello configuration and all five native SystemShortcut parameters emitted")
        assert not ids & auto, 'Duplicate shortcut provider'
        assert 'ClearSignPreventiveIntent' not in actions, 'Signing action leaked into widget'
        assert actions['AdvanceSmall21'].get('allowedTargets') == target
        assert actions['AdvanceSmall21'].get('isDiscoverable') is True
        assert 'SelectPage' in actions
print('Host registration, identical external action targets, widget navigation, original identifier verified. Runtime routing still requires device validation.')
