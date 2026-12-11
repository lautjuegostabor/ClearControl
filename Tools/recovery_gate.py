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
