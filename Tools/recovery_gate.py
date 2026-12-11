import pathlib
w=pathlib.Path('Widget/ConnectivityControls.swift').read_text()
g=pathlib.Path('Shared/GlobalState.swift').read_text()
b=pathlib.Path('Shared/ConnectivityIntent.swift').read_text()
assert 'Sin confirmar' not in w and 'Última lectura:' not in w
assert 'snapshot.charging && id == "ahorro" ? "Cargando" : (enabled ? "Activado" : "Desactivado")' in w
assert 'Image(spec.off).renderingMode(.template).foregroundStyle(.secondary)' not in w
assert '.disablesControlStateCaching()' in w
assert 'case "wifi", "datos", "airdrop"' in g
assert 'observation("wifi", wifi.value, false,' in g
assert 'observation("datos", cellular.value, false,' in g
assert 'let deadline = Date().addingTimeInterval(2.5)' in b
assert 'ConnectivityBridge.acknowledge(requestID.lowercased())' in b
print('Regression gates passed; runtime validation still required.')

assert 'ActionCompletionSignal.register(token)' in b
assert 'ActionCompletionSignal.post(requestID)' in b
assert 'ccActionAckCheck(ackToken)' in b
assert b.index('ActionCompletionSignal.register(token)') < b.index('identifier = "clearcontrol." + token')

# New theme must not replace or mutate the previous two modes.
a=pathlib.Path('Shared/AppearancePreference.swift').read_text()
s=pathlib.Path('Tools/symbols.py').read_text()
assert all('case '+mode in a for mode in ('pastel','black','coloridoSmall','favoritesGreen','favoritesBlue'))
assert 'SCALE = 88 * 0.85 * 1.03 * 0.98' in s and 'make_anchored(name,spec,SCALE)' in s and "make_anchored(name+'_small',small,SCALE)" in s
assert 'ControlState.write(spec.stateID, requested)' in w
assert 'ControlSpec.kinds(for: spec.request(requested))' in w
assert 'Image("cc_wifi_on")' in w and 'Image("cc_wifi_on_small")' in w
assert w.count('provider: AppearanceValueProvider()')==2
assert 'appearance.symbol(spec.off)' in w
print('Theme isolation checks passed.')

# Explicit checks for 0.6.12 visual changes, and preservation of alias actions.
import json
c={x['id']:x for x in json.loads(pathlib.Path('controls.json').read_text())}
t=json.loads(pathlib.Path('theme-assets.json').read_text())['overrides']
assert len(c)==28 and c['datos_router']['name']==c['datos_alt']['name']==c['datos']['name']
assert c['wifi_alt']['name']==c['wifi']['name'] and c['chatgpt_taco']['name']==c['chatgpt']['name']
assert 'cc_linterna_on' not in t and 'cc_linterna_off' not in t
assert 'icons8-group-96.png' in t['cc_airdrop_on']['source']
assert 'icons8-cloud-business-96.png' in t['cc_airdrop_off']['source']
for state in ('on','off'):
    assert pathlib.Path(c['datos_router'][state]['file']).read_bytes()==pathlib.Path(c['datos'][state]['file']).read_bytes()
assert 'case "datos_alt", "datos_router": return "datos"' in pathlib.Path('Shared/ControlCatalog.swift').read_text()
