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


# Appearance experiment: operate on the final symbol template, NOT on source viewBox.
# Keep every margin/capline/baseline guide untouched and every original asset intact.
import shutil
number = r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?'
token = re.compile(number + r'|[A-Za-z]')
def coordinates(d):
    matches=list(token.finditer(d))
    assert not re.sub(r'[\s,]+','',token.sub('',d)), 'Unparsed path data'
    result=[]
    cmd=None
    pos=0
    for m in matches:
        t=m.group()
        if re.fullmatch('[A-Za-z]',t):
            assert t in 'MLCQSTHVZ', f'Unexpected path command {t}'
            cmd=t
            pos=0
            continue
        assert cmd is not None and cmd != 'Z'
        axis=0 if cmd=='H' else 1 if cmd=='V' else pos%2
        result.append((m,axis,float(t)))
        pos+=1
    return result

def reduced(svg, factor):
    tree=ET.fromstring(svg)
    symbols=next(e for e in tree.iter() if e.attrib.get('id')=='Symbols')
    guides=next(e for e in tree.iter() if e.attrib.get('id')=='Guides')
    before=ET.tostring(guides)
    # SwiftDraw can emit paths directly in Symbols or within variant groups.
    # Locate path-bearing masters by their actual XML structure, not a fixed nesting.
    def local(e): return e.tag.split('}')[-1] if isinstance(e.tag,str) else ''
    def path_nodes(e): return [p for p in e.iter() if local(p)=='path' and 'd' in p.attrib]
    def groups(e):
        direct=[p for p in e if local(p)=='path' and 'd' in p.attrib]
        if direct:
            yield direct
        for child in e:
            if local(child) == 'g':
                yield from groups(child)
    batches=list(groups(symbols))
    # In single-master exports, colored paths may instead be stored in a
    # referenced definition. Group annotated paths by their immediate parent.
    if not batches:
        batches=[]
        for parent in tree.iter():
            selected=[p for p in parent if local(p)=='path' and 'd' in p.attrib and 'multicolor-' in p.attrib.get('class','')]
            if selected: batches.append(selected)
    assert batches, [(local(e),e.attrib.get('id'),len(path_nodes(e))) for e in symbols]
    masters=0
    for paths in batches:
        assert all('transform' not in p.attrib for p in paths), 'Unexpected path transform'
        data=[coordinates(p.attrib['d']) for p in paths]
        xs=[v for points in data for _,axis,v in points if axis==0]
        ys=[v for points in data for _,axis,v in points if axis==1]
        assert xs and ys
        center=((min(xs)+max(xs))/2,(min(ys)+max(ys))/2)
        for p,points in zip(paths,data):
            old=p.attrib['d']
            chunks=[]
            end=0
            for m,axis,v in points:
                chunks.extend((old[end:m.start()],f'{center[axis]+factor*(v-center[axis]):.6f}'))
                end=m.end()
            chunks.append(old[end:])
            p.set('d',''.join(chunks))
        masters+=1
    assert masters>=1, 'No master scaled'
    assert ET.tostring(guides)==before, 'Guide geometry changed'
    return ET.tostring(tree,encoding='unicode')

def variant(source_name,target_name,edit):
    original=assets/(source_name+'.symbolset')
    folder=assets/(target_name+'.symbolset')
    folder.mkdir(exist_ok=True)
    metadata=json.loads((original/'Contents.json').read_text())
    source_file=metadata['symbols'][0]['filename']
    svg=(original/source_file).read_text()
    updated=edit(svg)
    assert updated!=svg
    (folder/source_file).write_text(updated)
    (folder/'Contents.json').write_text(json.dumps(metadata))
    ET.fromstring(updated)

def tint_primary(svg):
    assert 'multicolor-0:custom' in svg
    # Explicit blue primary layer; avoids relying on an unverified annotation.
    changed=re.sub(r'(\.multicolor-0:custom\s*\{[^}]*?fill\s*:\s*)#[0-9a-fA-F]{6}',r'\g<1>#007AFF',svg)
    assert changed!=svg, 'Missing primary fill'
    assert 'multicolor-1:custom' in changed and 'multicolor-2:custom' in changed
    return changed

variant('cc_wifi_on','cc_test_wifi_tint_on',tint_primary)
for state in ['on','off']:
    for scale in [85,75]:
        variant('cc_wifi_'+state, f'cc_test_wifi_{scale}_{state}', lambda svg: reduced(svg,scale/100))
print('Validated 5 isolated Wi-Fi experiment assets; original 37 assets remain unchanged')
