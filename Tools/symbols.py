import json, pathlib, subprocess, re, xml.etree.ElementTree as ET
root=pathlib.Path(__file__).resolve().parents[1]
assets=root/'Widget'/'Symbols.xcassets'
assets.mkdir(exist_ok=True)
info={'author':'xcode','version':1}
(assets/'Contents.json').write_text(json.dumps({'info':info}))
controls=json.loads((root/'controls.json').read_text())
assert len(controls)==28 and len({x['id'] for x in controls})==28
expected={s['asset']:s for c in controls for s in [c.get('on'),c.get('off'),c.get('charging')] if s}
assert len(expected)==48
import tempfile
ET.register_namespace('', 'http://www.w3.org/2000/svg')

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
def scaled_path(d,factor,cx,cy):
    chunks=[]
    end=0
    for m,axis,v in coordinates(d):
        chunks.extend((d[end:m.start()],f'{(cx if axis==0 else cy)+factor*(v-(cx if axis==0 else cy)):.6f}'))
        end=m.end()
    chunks.append(d[end:])
    return ''.join(chunks)


def make_anchored(name,spec,scale):
    original=root/spec['file']
    xml=ET.parse(original).getroot()
    visible=list(xml.findall('{*}path'))
    count=len(visible)
    assert visible and [p.attrib['fill'].upper() for p in visible]==spec['colors'], name
    assert not any('opacity' in attr for p in visible for attr in p.attrib), name
    # Match the original glyph's rectangular extent, rather than a 96x96
    # square: a square anchor over-shrinks wide icons (as on the Wi-Fi test).
    coords=[(axis,v) for p in visible for _,axis,v in coordinates(p.attrib['d'])]
    x0,x1=min(v for a,v in coords if a==0),max(v for a,v in coords if a==0)
    y0,y1=min(v for a,v in coords if a==1),max(v for a,v in coords if a==1)
    cx,cy=(x0+x1)/2,(y0+y1)/2
    assert x1>x0 and y1>y0, name
    for p in visible:
        p.set('d',scaled_path(p.attrib['d'],scale/100,cx,cy))
    w=min(1,(x1-x0)/8,(y1-y0)/8)
    ring=f'M {x0} {y0} L {x1} {y0} L {x1} {y1} L {x0} {y1} Z M {x0+w} {y0+w} L {x0+w} {y1-w} L {x1-w} {y1-w} L {x1-w} {y0+w} Z'
    xml.set('width','118.518519')
    xml.set('height','118.518519')
    xml.set('viewBox','-11.259259 -11.259259 118.518519 118.518519')
    # Thin rectangular ring anchors the outer bounds without covering the artwork,
    # even if a host ignores transparency. Use a unique sentinel color.
    anchor=ET.SubElement(xml,'{'+NS+'}path',{
        'fill':'#13AB57','fill-rule':'nonzero',
        'class':f'monochrome-{count} multicolor-{count}:custom hierarchical-{count}:primary',
        'd':ring})
    style=xml.find('{*}style')
    assert style is not None
    style.text=(style.text or '')+f'\n.monochrome-{count} {{ fill:#000000; }}\n.multicolor-{count}:custom {{ fill:#13AB57; }}\n.hierarchical-{count}:primary {{ fill:#000000; }}\n'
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
    if name in ('cc_chatgpt_r2_button_v2', 'cc_chatgpt_r2_button_v2_small'):
        # SwiftDraw may assign multiple layers the same hierarchy. Explicitly
        # annotate the generated layer indexes by actual solid multicolor fill.
        target = {'#595959':'secondary','#ffffff':'primary','#4c4c4c':'tertiary'}
        layer_levels = {}
        for color,level in target.items():
            hits=[m.group(1) for m in matches if color in m.group(2).lower()]
            assert len(hits)==1,(name,color,hits)
            layer_levels[hits[0]]=level
        assert len(layer_levels)==3
        eye_index=next(i for i,v in layer_levels.items() if v=='tertiary')
        def update_hierarchy(value):
            return re.sub(r'hierarchical-(\d+):(?:primary|secondary|tertiary)',lambda m:'hierarchical-'+m.group(1)+':'+layer_levels.get(m.group(1),m.group(0).split(':')[-1]),value)
        for node in tree.iter():
            if node.tag.endswith('style') and node.text:
                node.text=update_hierarchy(node.text)
                # The lens is a physical cutout in the dome; if the host
                # enforces monochrome, clear the lens layer instead of painting
                # it white on white. Full multicolor retains its solid fill.
                node.text=re.sub(r'(\.monochrome-'+eye_index+r'\s*\{)([^}]*)(\})',lambda m:m.group(1)+m.group(2).rstrip().rstrip(';')+'; -sfsymbols-clear-behind:true; '+m.group(3),node.text)
            if 'class' in node.attrib:
                node.set('class',update_hierarchy(node.get('class')))
        print(name,'explicit hierarchy',layer_levels,'monochrome lens cutout',eye_index)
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
    if name in ('cc_chatgpt_r2_button_v2', 'cc_chatgpt_r2_button_v2_small'):
        for idx,level in layer_levels.items():
            assert 'hierarchical-'+idx+':'+level in final,(name,idx,level)
        assert '-sfsymbols-clear-behind:true' in final
    dest.write_text(final)
    (folder/'Contents.json').write_text(json.dumps({'info':info,'properties':{},'symbols':[{'filename':dest.name,'idiom':'universal'}]}))
    print(f'{name}: visible scale {scale}%, anchor layer {index}, hidden in {n} CSS rules and {anchor_nodes} nodes')


# Every theme uses exactly the same effective geometry scale.
SCALE = 88 * 0.85 * 1.03 * 0.98
theme = json.loads((root/'theme-assets.json').read_text())
for name,spec in expected.items():
    make_anchored(name,spec,SCALE)
    small = dict(spec)
    if name == 'cc_wifi_on':
        small.update(file='Artwork/cc_wifi_on_small.svg', colors=['#72A9D6','#A9CBE5','#72A9D6'])
    make_anchored(name+'_small',small,SCALE)
for spec in list(theme['overrides'].values()) + theme['additional']:
    make_anchored(spec['asset'],spec,SCALE)
required = set(expected) | {n+'_small' for n in expected} | {s['asset'] for s in list(theme['overrides'].values()) + theme['additional']}
assert len(required)==117
assert all((assets/(n+'.symbolset')/'Contents.json').exists() for n in required)
print(f'Validated {len(required)} symbols at unified visible scale {SCALE:.3f}%')
