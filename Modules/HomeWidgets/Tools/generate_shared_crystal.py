#!/usr/bin/env python3
"""Crystal v6 optics without design-specific frame, panel outline or rail."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image

def build(width, height, output):
    y, x = np.mgrid[0:height, 0:width]
    u, v = x/(width-1), y/(height-1)
    a = np.full((height, width), .125)
    prem = a[..., None]*np.array([173,177,182], dtype=float)
    def over(rgb, strength):
        nonlocal a, prem
        strength = np.broadcast_to(strength, (height,width))
        prem = np.array(rgb)*strength[...,None] + prem*(1-strength[...,None])
        a = strength + a*(1-strength)
    over((0,0,0), .15)
    over((0,0,0), .15)
    top = np.exp(-((v-.015)/.125)**2)*(.34+.66*np.exp(-((u-.23)/.50)**2))
    left = np.exp(-(u/.055)**2)*np.exp(-((v-.22)/.55)**2)
    lower = np.exp(-((1-v)/.095)**2)*(.40+.60*u)
    over((242,244,247), .115*top+.035*left)
    over((218,227,237), .047*lower)
    rgba = np.concatenate([np.rint(prem/a[...,None]),np.rint(a[...,None]*255)],axis=-1).clip(0,255).astype(np.uint8)
    image = Image.fromarray(rgba)
    assert image.mode == "RGBA" and image.size == (width,height)
    assert 93 <= image.getpixel((width//2,height//2))[3] <= 99
    assert image.getpixel((width//4, 0))[3] > image.getpixel((width//2,height//2))[3]
    assert 0 < rgba[:,:,3].min() <= rgba[:,:,3].max() < 255
    image.save(output,optimize=True)
    print(output, image.size, image.mode)

if __name__ == "__main__":
    directory = Path(sys.argv[1])
    build(800,800,directory/"CrystalSharedSmall.png")
    build(1480,708,directory/"CrystalSharedMedium.png")
