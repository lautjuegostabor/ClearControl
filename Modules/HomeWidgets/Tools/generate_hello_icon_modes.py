#!/usr/bin/env python3
import base64, hashlib, json, pathlib, sys
import numpy as np
from PIL import Image
from io import BytesIO

# Original calendar--v1 from the verified Icons8 artifact, not the opaque blue derivative.
CALENDAR = 'iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAACXBIWXMAAAsTAAALEwEAmpwYAAACiElEQVR4nO2dT2pUQRDGv52YG2hU3JgLiIKrZK+IiwlMnSHPBOY2IngA96I3MMNcQPAWZszbRFoGaiHCPP803VX16vvBtwq1qP691+mpHhiAEEIIIYQQQgghhJD/4wGA1wA+AfgCYAugBM9We9n1NAC4D4ccAngD4MbBgpXG+QHgPYCHcMIrAFcOFqZ0zjcAL60X/0KfCOvFKIZvw7nlk5958csvErq/CfeSbjtlYju621PAOwdNF2d52/OomeG0U/4xN7ozNOfcQbPFac56CPjooNHiNB96CPjqoNHiNLtPzM3h6Qd7s1ub5lg3WZyHAkABqdMc6waL8zRHGEyFAkABqdMc6wbFeSgAFJA6zbFuUJyHAkAB1RkArAGMmg2AVZD68AKGPRPXrf7Ne314AeuJj/mXAerDCxgnFuA6QP2sBXwPUB9ewGZiAT4HqA8vYLXnW9VX+q0D7/XhBYieNi51z73WJ+8sSP0sBEjgUAAoIHWaY92gOA8FgAJSpznWDYrzUAAoIPQ8X6LfB1jP44fs9wHW8/h19vsA63n8mP0+wHoeP2a/D7Cex2+y3wdYz+NXvA+IPc8X3gcgdCgAFJA6zbFuUJyHAkABqdMc6wbFeSgAFBB6ni/RBVjP44fK+vACrOfx68r68AKs5/FjZb17Aaczn+dLRRY9BLxwPo/fVNbX5HkPASfO5/GryvqaHPcQcDTzeb5U5FEPAQcAlh2akWBZ6tp04amDhsVZnqAjt/U/vnXT4iQLXZOu3OFWBNE12P2CiAlHySUsdQ1MOUy6HS0sn/zfuQXgcZK3YQngmcWe/zcc6Fn4RD8V/mlsIQFyqr0ca2/djpqEEEIIIYQQQgghBLPiJ8if4yyetI/DAAAAAElFTkSuQmCC'
WHITE=(255,255,255); BLUE=(115,168,217); GREEN=(115,186,158); YELLOW=(204,176,107)

def distance(mask):
    # Nearest opaque/soft plateau, keeping the original antialiased edges.
    coords=np.argwhere(mask); h,w=mask.shape
    if not len(coords): return np.full((h,w),1e6)
    grid=np.indices((h,w)).reshape(2,-1).T
    out=[]
    for start in range(0,len(grid),128):
        delta=grid[start:start+128,None,:]-coords[None,:,:]
        out.extend(np.min(np.sum(delta*delta,axis=2),axis=1))
    return np.array(out).reshape(h,w)

def weather_colors(g,a):
    h,w=a.shape; y,x=np.indices((h,w))
    soft=np.full((h,w,3),WHITE,dtype=float); strong=soft.copy()
    if g in ('sun','wet','duststorm'):
        return np.full_like(soft, BLUE if g=='wet' else YELLOW)
    if g in ('sunrise','sunset'):
        rgb=np.full_like(soft,YELLOW); rgb[y<32]=WHITE; return rgb
    if g=='moon-and-stars': soft[:]=YELLOW
    elif g=='moon-and-sun': return np.full_like(soft,YELLOW)
    elif g in ('night','night-wind','hail-night'):
        strong[(x<43)&(y<46)]=YELLOW
    elif g in ('heavy-rain','moderate-rain','rainfall','torrential-rain'): strong[:]=BLUE
    elif g=='cloud-lightning': strong[:]=YELLOW
    elif g=='rain-cloud':
        strong[:]=BLUE; strong[(x<50)&(y<58)]=YELLOW
        # Disc enclosed by the original sun rays; no new outline.
        soft[((x-24)**2+(y-32)**2)<10**2]=YELLOW
    else: return soft
    ds=distance(a==178); df=distance(a>=250)
    # The 178-alpha cloud and 255-alpha foreground are distinct layers.
    # At overlapping antialiased boundaries interpolate only RGB, never alpha.
    weight=np.where(a>178,np.clip((a.astype(float)-178)/77,0,1),(df<ds).astype(float))
    return soft*(1-weight[...,None])+strong*weight[...,None]

def generate(folder):
    raw=base64.b64decode(CALENDAR)
    assert hashlib.sha256(raw).hexdigest()=='a2ffea975fcdf0d4ef67b2aed5d3d30f8dcc30c84959119ca5c5e29f22db2c74'
    sources=[('SmallInfoCalendar.png',Image.open(BytesIO(raw)).convert('RGBA'),BLUE)]
    for n in ('SmallInfoEventPlus.png','SmallInfoEventOne.png'):
        sources.append((n,Image.open(folder/n).convert('RGBA'),GREEN))
    weather=sorted(folder.glob('AlbumWeather-*.png')); assert len(weather)==22
    for p in weather: sources.append((p.name,Image.open(p).convert('RGBA'),None))
    manifest={}
    for name,source,color in sources:
        a=np.asarray(source)[:,:,3]; assert source.size==(96,96)
        assert a.min()==0 and a.max()>0
        if color is not None: assert np.count_nonzero(a==89)>100 and np.count_nonzero(a==255)>100,name
        for mode in ('White','Grimoire'):
            rgb=np.full((*a.shape,3),WHITE,dtype=float) if mode=='White' else (np.full((*a.shape,3),color,dtype=float) if color else weather_colors(name.removeprefix('AlbumWeather-').removesuffix('.png'),a))
            out=np.dstack((np.rint(rgb).astype('uint8'),a)); path=folder/('Hello'+mode+'-'+name)
            Image.fromarray(out,'RGBA').save(path)
            check=np.asarray(Image.open(path).convert('RGBA'))
            assert np.array_equal(check[:,:,3],a),name
            assert np.array_equal(check[:,:,:3],out[:,:,:3]),name
            manifest[path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
    assert len(manifest)==50
    (folder/'HelloIconManifest.json').write_text(json.dumps(manifest,indent=2))
    print('50 assets checked against original alpha; calendar uses exact 89/255 layers.')

if __name__=='__main__': generate(pathlib.Path(sys.argv[1]))
