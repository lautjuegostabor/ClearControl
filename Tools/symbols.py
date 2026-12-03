import json, pathlib, subprocess
root = pathlib.Path(__file__).resolve().parents[1]
assets = root / 'Widget' / 'Symbols.xcassets'
assets.mkdir(exist_ok=True)
info = {'author':'xcode','version':1}
(assets/'Contents.json').write_text(json.dumps({'info':info}))
for source in sorted((root/'Artwork').glob('*.svg')):
    folder = assets/(source.stem+'.symbolset')
    folder.mkdir(exist_ok=True)
    dest = folder/source.name
    is_plumpy = source.stem.startswith('cc_wifi_plumpy_')
    args = ['swiftdraw', str(source), '--format', 'sfsymbol', '--output', str(dest)]
    if source.stem == 'cc_wifi_disk_full':
        # A 56.82-unit alignment box lets the 100-unit disk extend beyond the guides.
        insets = '21.59,21.59,21.59,21.59'
        for option in ['--insets', '--ultralight-insets', '--black-insets']:
            args.extend([option, insets])
    subprocess.run(args, check=True)
    assert dest.stat().st_size > 0
    if is_plumpy:
        svg = dest.read_text()
        color = '#ffffff' if source.stem.endswith('_white') else '#000000'
        assert 'multicolor-0:custom' in svg and 'multicolor-1:custom' in svg and 'multicolor-2:custom' in svg, 'SwiftDraw lost color annotations'
        import re
        expected_alpha = (0.75, 0.34902, 0.75) if source.stem.endswith('_active') else (1, 0.34902, 1)
        for index in range(3):
            match = re.search(r'\.multicolor-' + str(index) + r':custom\s*\{([^}]+)\}', svg, re.I)
            assert match and color in match.group(1).lower(), 'Color not retained: ' + source.stem
            alpha = re.search(r'opacity\s*:\s*([0-9.]+)', match.group(1))
            assert alpha and abs(float(alpha.group(1)) - expected_alpha[index]) < 0.0001, 'Alpha not retained: ' + source.stem
    properties = {} if is_plumpy else {'symbol-rendering-intent':'template'}
    (folder/'Contents.json').write_text(json.dumps({'info':info,'properties':properties,'symbols':[{'filename':source.name,'idiom':'universal'}]}))
