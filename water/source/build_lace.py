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
# Previous atlas consumed five whole noise fields before authoring the foam.
# Advance the RNG identically to keep the original B/A channels bit-for-bit.
for _ in range(5):
 rng.normal(size=(n,n))

def upstream_normal():
 folder=Path(__file__).with_name("godotlearning-cc0")
 coarse=np.asarray(Image.open(folder/"water_normal_a.png").convert("RGB"))
 fine=np.asarray(Image.open(folder/"water_normal_b.png").convert("RGB"))
 assert coarse.shape == (256,256,3) and fine.shape == (512,512,3)
 # Bilinear + periodic halo so the interpolator sees the opposite edge.
 halo=2
 wrapped=np.pad(coarse,((halo,halo),(halo,halo),(0,0)),mode="wrap")
 zoom=2
 m=halo*zoom
 image=Image.fromarray(wrapped).resize((n+2*m,n+2*m),Image.Resampling.BILINEAR)
 main=np.asarray(image)[m:m+n,m:m+n,:2]
 # Map B contributes small wind wrinkles rather than replacing long creases.
 return np.uint8(np.round(.76*main+.24*fine[:,:,:2]))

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
packed=np.empty((n,n,4),dtype=np.uint8)
packed[:,:,:2]=upstream_normal()
packed[:,:,2]=np.uint8(np.round(np.clip(foam,0,1)*255))
packed[:,:,3]=np.uint8(np.round(variation*255))
Image.fromarray(packed).save(Path(__file__).resolve().parents[1] / "capillary_lace.png", optimize=True)
