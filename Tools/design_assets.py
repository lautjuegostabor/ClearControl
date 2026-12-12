import json, pathlib, subprocess, tempfile, xml.etree.ElementTree as ET
root=pathlib.Path(__file__).resolve().parents[1]
app=root/'App'
assets=app/'DesignAssets.xcassets'
assets.mkdir(exist_ok=True)
info={'author':'xcode','version':1}
(assets/'Contents.json').write_text(json.dumps({'info':info}))
icon=assets/'AppIcon.appiconset'
icon.mkdir(exist_ok=True)
approved = root/'Artwork/grimoire-launcher.jpg'
if approved.exists():
    subprocess.run(['sips','-s','format','png','-z','1024','1024',str(approved),'--out',str(icon/'icon.png')],check=True)
else:
    subprocess.run(['swiftdraw',str(root/'Artwork/app-icon.svg'),'--format','png','--size','1024x1024','--output',str(icon/'icon.png')],check=True)
(icon/'Contents.json').write_text(json.dumps({'info':info,'images':[{'filename':'icon.png','idiom':'universal','platform':'ios','size':'1024x1024'}]}))
# The extension originates local notifications. Supply its own copy of the
# temporary build artwork, with explicit bundle metadata in project.yml.
# The private packager replaces both extension icons with brand-frieren.png.
# Host launcher icon remains unchanged.
for size, suffix in [(60,''),(120,'@2x'),(180,'@3x')]:
    subprocess.run(['sips','-z',str(size),str(size),str(icon/'icon.png'),'--out',str(root/'Widget'/('GrimoireNotificationIcon'+suffix+'.png'))],check=True)
# Use the exact same approved extension artwork in the home widget extension.
widget_dir=root/'Modules/HomeWidgets/Widget'
if widget_dir.is_dir():
    import shutil
    for suffix in ('','@2x','@3x'):
        name='GrimoireNotificationIcon'+suffix+'.png'
        shutil.copyfile(root/'Widget'/name,widget_dir/name)
brand=assets/'BrandMark.imageset'
brand.mkdir(exist_ok=True)
subprocess.run(['swiftdraw',str(root/'Artwork/app-icon.svg'),'--format','png','--size','144x144','--output',str(brand/'mark.png')],check=True)
(brand/'Contents.json').write_text(json.dumps({'info':info,'images':[{'filename':'mark.png','idiom':'universal'}]}))
controls=json.loads((root/'controls.json').read_text())
ids=['avion','airdrop','wifi','datos','bluetooth','hotspot','vpn','linterna','rotacion','ahorro','nocturna','punto_blanco','oscuro','silencio','no_molestar','lector_qr','qr','chatgpt','brillo_min','charging','chatgpt_r2','refresh_stark','refresh_fantasy','datos_alt','wifi_alt','chatgpt_taco','reloj','datos_router','renovar_firma']
by_id={c['id']:c for c in controls}
theme=json.loads((root/'theme-assets.json').read_text())
for mode in ['pastel','negro','colorido-small','colorido-small-green','favorites-green']:
    width=1200;height=1440
    chunks=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">']
    for i,id in enumerate(ids):
        cx=120+(i%5)*240;cy=120+(i//5)*240
        c=by_id['ahorro' if id=='charging' else id]
        spec=c['charging'] if id=='charging' else (c['on'] or c['off'])
        dark=id in ('lector_qr','chatgpt','brillo_min','chatgpt_r2','refresh_stark','refresh_fantasy','chatgpt_taco','reloj','renovar_firma')
        chunks.append(f'<circle cx="{cx}" cy="{cy}" r="102" fill="{("#3D3D41" if dark else "#F3F3F5")}"/>')
        factor=0.85*1.03*0.98
        chunks.append(f'<g transform="translate({cx-56*factor} {cy-56*factor}) scale({1.1666667*factor})">')
        source='Artwork/cc_wifi_on_small.svg' if mode=='colorido-small' and id=='wifi' else spec['file']
        if mode.startswith('favorites') and spec['asset'] in theme['overrides']:
            source=theme['overrides'][spec['asset']]['file']
        if mode in ('favorites-green','colorido-small-green') and id=='wifi_alt':
            source='Artwork/cc_wifi_alt_on_green.svg'
        if mode in ('favorites-green','colorido-small-green') and id=='wifi':
            source='Artwork/cc_wifi_on_favorites_green.svg'
        for p in ET.parse(root/source).getroot().findall('{*}path'):
            fill=p.attrib['fill'].upper()
            if mode=='negro' and not dark and id not in ('wifi','avion','oscuro','qr'):
                fill={'#E4CD92':'#A6A6A6','#A9CBE5':'#A6A6A6','#A7CCB5':'#A6A6A6','#E3B0B4':'#A6A6A6','#72A9D6':'#202020','#6CAF86':'#202020','#CBA14D':'#202020','#D58188':'#202020'}.get(fill,fill)
            chunks.append(f'<path d="{p.attrib["d"]}" fill="{fill}" fill-rule="nonzero"/>')
        chunks.append('</g>')
    chunks.append('</svg>')
    with tempfile.TemporaryDirectory() as tmp:
        src=pathlib.Path(tmp)/'preview.svg';src.write_text(''.join(chunks))
        subprocess.run(['swiftdraw',str(src),'--format','png','--size','1200x1440','--output',str(app/f'preview-{mode}.png')],check=True)
print('Generated AppIcon, BrandMark and five full updated previews.')
