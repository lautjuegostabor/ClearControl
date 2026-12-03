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
    input_path = source
    if source.stem == 'cc_wifi_plumpy_white':
        input_path = folder / 'template-input.svg'
        input_path.write_text(source.read_text().replace('#ffffff', '#000000'))
    args = ['swiftdraw', str(input_path), '--format', 'sfsymbol', '--output', str(dest)]
    if source.stem == 'cc_wifi_disk_full':
        # A 56.82-unit alignment box lets the 100-unit disk extend beyond the guides.
        insets = '21.59,21.59,21.59,21.59'
        for option in ['--insets', '--ultralight-insets', '--black-insets']:
            args.extend([option, insets])
    subprocess.run(args, check=True)
    if input_path != source:
        input_path.unlink()
    assert dest.stat().st_size > 0
    (folder/'Contents.json').write_text(json.dumps({'info':info,'properties':{'symbol-rendering-intent':'template'},'symbols':[{'filename':source.name,'idiom':'universal'}]}))
