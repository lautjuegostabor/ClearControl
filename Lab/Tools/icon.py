import json, pathlib, struct, zlib
p=pathlib.Path("App/Assets.xcassets/AppIcon.appiconset")
p.mkdir(parents=True,exist_ok=True)
(p/"Contents.json").write_text(json.dumps({"images":[{"filename":"Lab.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}},indent=2))
(p.parent/"Contents.json").write_text(json.dumps({"info":{"author":"xcode","version":1}}))
w=h=1024
buf=bytearray()
for y in range(h):
    buf.append(0)
    for x in range(w):
        dx=(x-512)/512;dy=(y-512)/512
        glow=max(0,1-(dx*dx+dy*dy)**0.5)
        c=(int(17+11*glow),int(26+26*glow),int(44+40*glow))
        # Stylized flask neck, tapered vessel and liquid, no external assets.
        outline = (370<=x<=654 and 235<=y<=265) or (426<=x<=456 and 265<=y<=470) or (568<=x<=598 and 265<=y<=470)
        if 470<=y<=730:
            half=70+(y-470)*0.68
            outline |= (abs(abs(x-512)-half)<17)
        outline |= (abs(x-512)<245 and 720<=y<=748)
        if 580<=y<=713 and abs(x-512)<(70+(y-470)*0.68-25):
            c=(64,177,186)
        if outline:c=(199,232,242)
        if (x-487)**2+(y-613)**2<14**2 or (x-553)**2+(y-656)**2<20**2:c=(224,250,251)
        buf.extend(c)
def chunk(t,d):return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
(p/"Lab.png").write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(buf,9))+chunk(b"IEND",b""))
