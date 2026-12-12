#!/usr/bin/env python3
"""Crystal v6: exact original Medium details and 15% darker base composite."""
import argparse, hashlib
from pathlib import Path
import numpy as np
from PIL import Image
W,H=1480,708
FRAME_HASH='ac8a7c257f1500ce5cfc953d5a1c5ec0ad9fb50444113447af28b936b91174ff'
HOST_W,HOST_H=1134,530

def build(frame_path,output):
    frame=Image.open(frame_path).convert('RGBA')
    assert frame.size==(W,H) and hashlib.sha256(frame.tobytes()).hexdigest()==FRAME_HASH
    art=np.array(frame)
    panel=art.copy(); panel[:,1200:]=0
    panel[:,:,3]=np.rint(panel[:,:,3].astype(float)*panel[:,:,0]/255).astype(np.uint8)
    panel[:,:,:3]=255
    rail=art.copy(); rail[:,:1200]=0
    # Keep original metal and shadow, with 2px overlap under existing live keys.
    rail[101:603,1250:1419]=0
    # Match content aspect-fit to the full-bleed texture on the target iPhone.
    k=(HOST_W/HOST_H)/(W/H)
    affine=(k,0,W/2*(1-k),0,1,0)
    def fit(a):
        return Image.fromarray(a).transform((W,H),Image.Transform.AFFINE,affine,resample=Image.Resampling.BICUBIC,fillcolor=(0,0,0,0))
    outline=fit(panel); rail=fit(rail)
    coverage=art[:,:,3].copy(); coverage[:,1200:]=0
    coverage=np.asarray(Image.fromarray(coverage).transform((W,H),Image.Transform.AFFINE,affine,resample=Image.Resampling.BILINEAR),dtype=float)/51
    coverage=np.clip(coverage,0,1)
    y,x=np.mgrid[0:H,0:W]; u=x/(W-1); v=y/(H-1)
    a=.10+.025*coverage
    prem=a[...,None]*np.array([173,177,182],dtype=float)
    def over(rgb,strength):
        nonlocal a,prem
        strength=np.broadcast_to(strength,(H,W))
        prem=np.array(rgb)*strength[...,None]+prem*(1-strength[...,None])
        a=strength+a*(1-strength)
    over((0,0,0),.15)
    # Local neutral attenuation only within the original inset, before highlights.
    over((0,0,0),.15*coverage)
    top=np.exp(-((v-.015)/.125)**2)*(.34+.66*np.exp(-((u-.23)/.50)**2))
    left=np.exp(-(u/.055)**2)*np.exp(-((v-.22)/.55)**2)
    lower=np.exp(-((1-v)/.095)**2)*(.40+.60*u)
    over((242,244,247),.115*top+.035*left)
    over((218,227,237),.047*lower)
    rgba=np.concatenate([np.rint(prem/a[...,None]),np.rint(a[...,None]*255)],axis=-1).clip(0,255).astype(np.uint8)
    surface=Image.fromarray(rgba)
    assert surface.getpixel((610,354))[3] in range(93,99)
    assert surface.getpixel((150,350))[3] in range(93,100)
    surface.alpha_composite(outline); surface.alpha_composite(rail)
    surface.save(output,optimize=True)
    assert rail.getpixel((round(740+(1334-740)/k),350))[3]==0
    assert rail.getbbox() and outline.getbbox()
    print('Crystal v6:',surface.size,surface.mode)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('output');p.add_argument('--frame',type=Path,default=Path('OriginalAssets/IMG_6090.png'));a=p.parse_args()
    build(a.frame,a.output)
