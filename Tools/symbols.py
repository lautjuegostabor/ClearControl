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


# Generate a full-sized geometry anchor before conversion, then hide only
# that layer in the exported symbol. All original visible fills stay solid.
NS='http://www.w3.org/2000/svg'
def scaled_path(d,factor):
    chunks=[]
    end=0
    for m,axis,v in coordinates(d):
        chunks.extend((d[end:m.start()],f'{48+factor*(v-48):.6f}'))
        end=m.end()
    chunks.append(d[end:])
    return ''.join(chunks)

def make_anchored(state,scale):
    original=root/'Artwork'/('cc_wifi_'+state+'.svg')
    xml=ET.parse(original).getroot()
    visible=list(xml.findall('{*}path'))
    count=len(visible)
    for p in visible:
        p.set('d',scaled_path(p.attrib['d'],scale/100))
    # Thin square ring anchors the outer bounds without covering the artwork,
    # even if a host ignores transparency. Use a unique sentinel color.
    anchor=ET.SubElement(xml,'{'+NS+'}path',{
        'fill':'#13AB57','fill-rule':'nonzero',
        'class':f'monochrome-{count} multicolor-{count}:custom hierarchical-{count}:primary',
        'd':'M 0 0 L 96 0 L 96 96 L 0 96 Z M 1 1 L 1 95 L 95 95 L 95 1 Z'})
    style=xml.find('{*}style')
    assert style is not None
    style.text=(style.text or '')+f'\n.monochrome-{count} {{ fill:#000000; }}\n.multicolor-{count}:custom {{ fill:#13AB57; }}\n.hierarchical-{count}:primary {{ fill:#000000; }}\n'
    name=f'cc_pastel_wifi_{scale}_{state}'
    folder=assets/(name+'.symbolset')
    folder.mkdir(exist_ok=True)
    dest=folder/(name+'.svg')
    with tempfile.TemporaryDirectory() as tmp:
        source=pathlib.Path(tmp)/(name+'.svg')
        ET.ElementTree(xml).write(source,encoding='unicode')
        args=['swiftdraw',str(source),'--format','sfsymbol','--output',str(dest)]
        for option in ['--insets','--ultralight-insets','--black-insets']:
            args.extend([option,'0,0,0,0'])
        subprocess.run(args,check=True)
    svg=dest.read_text()
    # SwiftDraw assigns one layer per path. Locate the unique sentinel by
    # its exported multicolor CSS rather than assuming a particular index.
    matches=list(re.finditer(r'\.multicolor-(\d+):custom\s*\{([^}]+)\}',svg,re.I))
    sentinel=[m for m in matches if '#13ab57' in m.group(2).lower()]
    assert len(sentinel)==1, (name,'missing unique anchor annotation',[(m.group(1),m.group(2)) for m in matches])
    index=sentinel[0].group(1)
    pattern=re.compile(r'(\.(?:monochrome|multicolor|hierarchical)-'+index+r'(?:\:[\w-]+)?\s*\{)([^}]*)(\})')
    def transparent(m):
        body=re.sub(r'(?<![-\w])(?:fill-opacity|opacity)\s*:[^;}]*(?:;|$)','',m.group(2))
        return m.group(1)+body.rstrip().rstrip(';')+'; opacity:0; fill-opacity:0; '+m.group(3)
    svg,n=pattern.subn(transparent,svg)
    assert n>=3,(name,'missing render-mode annotations',n)
    tree=ET.fromstring(svg)
    anchor_nodes=0
    for node in tree.iter():
        classes=node.attrib.get('class','').split()
        if any(c==f'monochrome-{index}' or c.startswith(f'multicolor-{index}:') or c.startswith(f'hierarchical-{index}:') for c in classes):
            node.set('opacity','0')
            node.set('fill-opacity','0')
            anchor_nodes+=1
    assert anchor_nodes>0,(name,'anchor class not present in exported geometry')
    # Audit the visible layers against the source catalog.
    final=ET.tostring(tree,encoding='unicode')
    for color in [p.attrib['fill'] for p in visible]:
        assert color.lower() in final.lower(), (name,color)
    assert re.search(r'\.multicolor-'+index+r':custom\s*\{[^}]*opacity:0',final)
    dest.write_text(final)
    (folder/'Contents.json').write_text(json.dumps({'info':info,'properties':{},'symbols':[{'filename':dest.name,'idiom':'universal'}]}))
    print(f'{name}: visible scale {scale}%, anchor layer {index}, hidden in {n} CSS rules and {anchor_nodes} nodes')

for state in ['on','off']:
    for scale in [80,65,50]:
        make_anchored(state,scale)
print('Validated 6 experimental anchored assets; original 37 assets unchanged')
