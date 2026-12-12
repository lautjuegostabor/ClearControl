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
assert b.index('ActionCompletionSignal.register(token)') < b.index('identifier = "grimoire." + token')

# New theme must not replace or mutate the previous two modes.
a=pathlib.Path('Shared/AppearancePreference.swift').read_text()
s=pathlib.Path('Tools/symbols.py').read_text()
assert all('case '+mode in a for mode in ('pastel','black','coloridoSmall','coloridoSmallGreen','favoritesGreen'))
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
assert len(c)==29 and c['datos_router']['name']==c['datos_alt']['name']==c['datos']['name']
assert c['wifi_alt']['name']==c['wifi']['name'] and c['chatgpt_taco']['name']==c['chatgpt']['name']
assert 'cc_linterna_on' not in t and 'cc_linterna_off' not in t
assert 'icons8-group-96.png' in t['cc_airdrop_on']['source']
assert 'icons8-cloud-business-96.png' in t['cc_airdrop_off']['source']
for state in ('on','off'):
    assert pathlib.Path(c['datos_router'][state]['file']).read_bytes()==pathlib.Path(c['datos'][state]['file']).read_bytes()
assert 'case "datos_alt", "datos_router": return "datos"' in pathlib.Path('Shared/ControlCatalog.swift').read_text()

# Exact original Pastel paths; colors are the only difference.
import xml.etree.ElementTree as ET
def paths(name):
    return ET.parse(pathlib.Path('Artwork')/(name+'.svg')).getroot().findall('{*}path')
base=paths('cc_wifi_on')
for name,colors in [('cc_wifi_on_small',['#72A9D6','#A9CBE5','#A9CBE5']),('cc_wifi_on_favorites_green',['#6CAF86','#A7CCB5','#A7CCB5'])]:
    current=paths(name)
    assert [x.attrib['d'] for x in current]==[x.attrib['d'] for x in base]
    assert [x.attrib['fill'] for x in current]==colors
assert 'case favoritesBlue' not in a
assert 'case coloridoSmallGreen' in a
assert 'raw == "favoritesBlue" ? .favoritesGreen' in a
assert 'Image("cc_wifi_on_favorites_green")' in w
assert 'preview-colorido-small-green' in a and 'preview-favorites-blue' not in a

assert c['renovar_firma']['off']['asset']=='cc_renew_signing_button'
assert 'RenewSigningControl()' in w
assert 'token: "renovar_firma"' in pathlib.Path('Shared/ControlCatalog.swift').read_text()
