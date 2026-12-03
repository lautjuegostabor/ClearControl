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
    args = ['swiftdraw', str(source), '--format', 'sfsymbol', '--output', str(dest)]
    if source.stem == 'cc_wifi_disk_full':
        # A 56.82-unit alignment box lets the 100-unit disk extend beyond the guides.
        insets = '21.59,21.59,21.59,21.59'
        for option in ['--insets', '--ultralight-insets', '--black-insets']:
            args.extend([option, insets])
    subprocess.run(args, check=True)
    assert dest.stat().st_size > 0
    (folder/'Contents.json').write_text(json.dumps({'info':info,'properties':{'symbol-rendering-intent':'template'},'symbols':[{'filename':source.name,'idiom':'universal'}]}))
