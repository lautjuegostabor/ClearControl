import json, pathlib, subprocess, re, xml.etree.ElementTree as ET
root=pathlib.Path(__file__).resolve().parents[1]
assets=root/'Widget'/'Symbols.xcassets'
assets.mkdir(exist_ok=True)
info={'author':'xcode','version':1}
(assets/'Contents.json').write_text(json.dumps({'info':info}))
controls=json.loads((root/'controls.json').read_text())
assert len(controls)==20 and len({x['id'] for x in controls})==20
expected={s['asset']:s for c in controls for s in [c.get('on'),c.get('off'),c.get('charging')] if s}
assert len(expected)==37
for name,spec in expected.items():
    source=root/spec['file']
    xml=ET.parse(source).getroot()
    paths=xml.findall('{*}path')
    assert paths and [p.attrib['fill'].upper() for p in paths]==spec['colors'], name
    assert not any('opacity' in attr for p in paths for attr in p.attrib), name
    folder=assets/(name+'.symbolset'); folder.mkdir(exist_ok=True)
    dest=folder/source.name
    # SwiftDraw auto alignment scales to the content; explicit padded alignment
    # is required. Use the SVG's original 96-point canvas to fit more conservatively.
    # Keep a symmetric margin outside the entire artboard; avoid negative insets
    # on versions of SwiftDraw that reject them by using a padded viewBox/canvas.
    import tempfile
    import copy
    padded=copy.deepcopy(xml)
    padded.set('width','118.518519'); padded.set('height','118.518519'); padded.set('viewBox','-11.259259 -11.259259 118.518519 118.518519')
    ET.register_namespace('', 'http://www.w3.org/2000/svg')
    with tempfile.TemporaryDirectory() as tmp:
        svg=pathlib.Path(tmp)/source.name
        ET.ElementTree(padded).write(svg,encoding='unicode')
        args=['swiftdraw',str(svg),'--format','sfsymbol','--output',str(dest)]
        for opt in ['--insets','--ultralight-insets','--black-insets']:
            args.extend([opt,'0,0,0,0'])
        subprocess.run(args,check=True)
    text=dest.read_text()
    for index,color in enumerate(spec['colors']):
        m=re.search(r'\.multicolor-'+str(index)+r':custom\s*\{([^}]+)\}',text,re.I)
        assert m and color.lower() in m.group(1).lower(), f'{name} layer {index}: missing {color}'
    (folder/'Contents.json').write_text(json.dumps({'info':info,'properties':{},'symbols':[{'filename':source.name,'idiom':'universal'}]}))
print('Validated all 37 symbol assets and 20 control definitions')
