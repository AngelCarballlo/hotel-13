"""Original tileable water data. RG capillary slopes, B foam lace, A broken cell coverage."""
import numpy as np
from scipy.ndimage import gaussian_filter
from pathlib import Path
from PIL import Image
n=512
rng=np.random.default_rng(74631)
yy,xx=np.mgrid[:n,:n].astype(float)
def g(s):
 a=gaussian_filter(rng.normal(size=(n,n)),s,mode="wrap")
 return (a-a.mean())/(a.std()+1.e-10)
warp1=g(16);warp2=g(23)
# Multi-directional wind wrinkles, displaced locally to avoid straight parallel sine lines.
z1=yy+8*warp1+2.7*g(7)
x1=xx+8*warp2
h=(1.5*np.sin((z1*15+x1*2)*2*np.pi/n+1.6*warp2)
  +0.48*np.sin((yy*34-xx*8)*2*np.pi/n+3*g(11))
  +0.85*np.sin((xx*14+yy*17)*2*np.pi/n+1.8*warp1)
  +0.45*g((2.2,6.8))+0.55*g((7,13))+0.32*g((1.15,3.8)))
hx=np.roll(h,-1,axis=1)-np.roll(h,1,axis=1)
hz=np.roll(h,-1,axis=0)-np.roll(h,1,axis=0)
def norm(a): return (a-a.mean())/a.std()
rr=0.5+np.tanh(norm(hx)*.82)*.46
gg=0.5+np.tanh(norm(hz)*.82)*.46
def cellular(cells,wx,wy):
 gx=(xx+wx)/n*cells; gy=(yy+wy)/n*cells
 ix=np.floor(gx).astype(int);iy=np.floor(gy).astype(int)
 jitter=rng.uniform(.09,.91,(cells,cells,2))
 d1=np.ones_like(gx)*999.;d2=d1.copy()
 for j in range(-2,3):
  for i in range(-2,3):
   jx,jy=(ix+i)%cells,(iy+j)%cells
   sx=ix+i+jitter[jy,jx,0]-gx;sy=iy+j+jitter[jy,jx,1]-gy
   d=sx*sx+sy*sy
   d2=np.minimum(d2,np.maximum(d1,d));d1=np.minimum(d1,d)
 return np.sqrt(d2)-np.sqrt(d1)
morph=g(38); r1=cellular(9,warp1*19+g(5)*1.8,warp2*17+g(7)*2.1)
r2=cellular(21,warp2*10+g(4)*1.5,warp1*9+g(4)*1.2)
foam=np.maximum(np.exp(-r1*r1/0.009)*(.8+.12*np.tanh(morph)),np.exp(-r2*r2/.006)*np.clip(.24+.23*morph,0,.7))
# Open-cell interiors and clusters vary across the tile. Alpha is data, never opacity itself.
variation=np.clip(.51+.14*g(17)+.105*g(6)+.035*g(1.7),0,1.)
a=np.stack((rr,gg,np.clip(foam,0,1),variation),axis=-1)
Image.fromarray(np.uint8(np.round(a*255))).save(Path(__file__).resolve().parents[1] / "capillary_lace.png", optimize=True)
