import concurrent.futures, json, pathlib, subprocess, tempfile, urllib.request, xml.etree.ElementTree as ET, struct
root=pathlib.Path(__file__).resolve().parents[1]
app=root/'App'
mapping={
'square_grid_2x2':['grid','dashboard-layout'], 'paintpalette':['paint-palette'], 'slider_horizontal_3':['settings','adjust'],
'shield_checkered':['shield','lock'], 'signature':['sign-document','signature','document'], 'doc_text':['document','file'], 'questionmark_circle':['help','question-mark','info'],
'arrow_up_right':['external-link','up-right'], 'arrow_clockwise_circle':['refresh'],
'arrow_clockwise':['refresh'], 'stethoscope':['stethoscope','medical-doctor'],
'bell':['notification','bell'], 'bell_slash':['alarm','mute'],
'person_badge_key':['key','password-key'], 'gear':['settings'],
'checkmark':['checked','checkmark'], 'checkmark_circle':['checked'],
'info_circle':['info'], 'doc_on_doc':['copy'], 'chevron_right':['chevron-right','forward'],
'trash':['trash','delete'], 'xmark':['cancel','close']
}
def validate_png(data):
    if data[:8]!=b'\x89PNG\r\n\x1a\n' or len(data)<150: return False
    return struct.unpack('>II',data[16:24])==(96,96)
def get(item):
    key,slugs,mode=item
    c1,c2=('ffffff','999999') if mode=='white' else ('202020','777777')
    for slug in slugs:
        try:
            req=urllib.request.Request(f'https://img.icons8.com/{c1}/{c2}/96/plumpy/{slug}.png',headers={'User-Agent':'Grimoire build / Icons8 attribution in Help'})
            with urllib.request.urlopen(req,timeout=12) as response: data=response.read(100000)
            if validate_png(data):
                (app/f'ui-{key}-{mode}.png').write_bytes(data)
                return key,mode,slug
        except Exception as e: print('Icons8 candidate failed:',key,slug,mode,type(e).__name__)
    return key,mode,None
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
    results=list(pool.map(get,[(k,v,m) for k,v in mapping.items() for m in ('black','white')]))
print('Icons8 acquisition:',json.dumps(results))
missing=[(k,m) for k,m,s in results if s is None]
if missing: print('Explicit SF fallback only for unavailable official resources:',missing)
# Existing Plumpy control glyphs, used as UI row icons; keep original glyph paths.
controls=json.loads((root/'controls.json').read_text())
for c in controls:
    spec=c['off']
    xml=ET.parse(root/spec['file']).getroot()
    visible=xml.findall('{*}path')
    for mode in ('black','white'):
        palette=['#777777','#202020'] if mode=='black' else ['#999999','#FFFFFF']
        chunks=['<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96">']
        for i,p in enumerate(visible):
            if c['id']=='chatgpt_r2':
                # Retain three distinct solid layers in the in-app list.
                fill=('#A6A6A6','#202020','#B3B3B3')[i] if mode=='black' else ('#595959','#FFFFFF','#4C4C4C')[i]
            else:
                fill=palette[0 if i==0 and len(visible)>1 else 1]
            chunks.append(f'<path d="{p.attrib["d"]}" fill="{fill}" fill-rule="nonzero"/>')
        chunks.append('</svg>')
        with tempfile.TemporaryDirectory() as tmp:
            src=pathlib.Path(tmp)/'ui.svg';src.write_text(''.join(chunks))
            subprocess.run(['swiftdraw',str(src),'--format','png','--size','96x96','--output',str(app/f'ui-{spec["asset"]}-{mode}.png')],check=True)
(app/'ui-icons-audit.json').write_text(json.dumps({'icons8':results,'missing':missing},indent=2))


# Dedicated widget-collection glyph: custom two-layer Plumpy-like silhouette.
# Unlike the old generic four-square icon, it includes one medium and two
# small cards. Generate locally and avoid a remote icon dependency.
for mode in ("black", "white"):
    svg = '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96"><rect x="10" y="12" width="76" height="30" rx="8" fill="#202020" opacity=".52"/><rect x="10" y="49" width="34" height="35" rx="8" fill="#202020"/><rect x="51" y="49" width="35" height="35" rx="8" fill="#202020" opacity=".52"/><rect x="20" y="21" width="34" height="4" rx="2" fill="#202020"/><rect x="20" y="29" width="21" height="4" rx="2" fill="#202020"/></svg>'
    with tempfile.TemporaryDirectory() as tmp:
        src=pathlib.Path(tmp)/"widget.svg"
        src.write_text(svg)
        subprocess.run(["swiftdraw",str(src),"--format","png","--size","96x96","--output",str(app/f"ui-widget_catalog-{mode}.png")],check=True)
