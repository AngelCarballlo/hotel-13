"""Rebuild the original painted horizon and two-channel dune grain. No input imagery."""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from PIL import Image, ImageDraw
import math,random

OUT=Path(__file__).resolve().parents[1]/"assets"; OUT.mkdir(exist_ok=True)
W,H=2560,1280
u,v=np.meshgrid((np.arange(W,dtype="f")+.5)/W,(np.arange(H,dtype="f")+.5)/H)
az=(u-.5)*2*np.pi; el=(.5-v)*np.pi
rng=np.random.default_rng(4113)
def noise(x,y,nx,ny):
    grid=rng.random((ny,nx),dtype=np.float32)
    return map_coordinates(grid,[y*ny,x*nx],order=1,mode="grid-wrap",prefilter=False)
def mix(a,b,t): return np.asarray(a)*(1-t[...,None])+np.asarray(b)*t[...,None]
def sat(x):return np.clip(x,0,1)
def smooth(x):x=sat(x);return x*x*(3-2*x)
def srgb(a):return np.array(a,dtype='f')/255.
def sky():
    h=sat(np.sin(el))
    f=np.power(h,.60)
    c=mix(srgb([238,226,194]),srgb([52,112,150]),f)
    # The clear lower wedge gives waves their own strong horizon line.
    t=np.exp(-np.power((h-.185)/.24,2))*.33
    c=mix(c,srgb([164,200,209]),t)
    sun=np.array([-.47,.24,-.85]); sun=sun/np.linalg.norm(sun)
    d=np.clip(np.cos(el)*np.sin(az)*sun[0]+np.sin(el)*sun[1]-np.cos(el)*np.cos(az)*sun[2],-1,1)
    g=sat((d+1)/2)
    c=mix(c,srgb([252,213,167]),.33*g**9)
    # Flat-bottomed, scalloped cloud banks: broad masses, not uniform noise.
    yu=v+.025*np.sin(az*2+.6)+.012*np.cos(az*3)
    broad=noise(u,yu,12,10)*.60+noise(u,yu,26,26)*.28+noise(u,yu,55,48)*.12
    mid=noise(u,yu,102,100)*.53+noise(u,yu,210,194)*.26+noise(u,yu,460,410)*.14+noise(u,yu,790,640)*.07
    density=.74*broad+.26*mid
    bankmask=smooth((h-.025)/.1)*np.exp(-((h-.235)/.25)**2)
    body=smooth((density-.51)/.22)*bankmask
    underside=sat((.6-broad)*1.8+h*.45)
    cc=mix(srgb([249,239,211]),srgb([133,162,183]),underside)
    c=mix(c,cc,body*.87)
    # Hairline high-altitude wind streaks; retain empty sky between them.
    curve=v+.058*np.sin(az+.2)+.012*np.sin(az*3.)
    wisp=.7*noise(u+v*.45,curve,8,158)+.3*noise(u+v*.7,curve,21,330)
    wispm=smooth((wisp-.58)/.31)*smooth((h-.20)/.16)*np.exp(-((h-.60)/.28)**2)
    c=mix(c,srgb([229,227,218]),wispm*.33)
    # Solar aureole, small hot core. Exact direction shared with the water shader.
    a=np.arccos(d)
    c=mix(c,srgb([255,226,174]),.56*np.exp(-a/.125))
    c=mix(c,srgb([255,241,199]),.85*np.exp(-a/.028))
    c=mix(c,srgb([255,252,226]),1-smooth((a-.0078)/.0022))
    # Layered headlands angularly fixed at great distance; aperture in the western stack.
    # Point lists are composed by hand so the horizon doesn't look sinusoidal.
    deg=az*180/np.pi; vdeg=el*180/np.pi
    def coast(points,tint,layer,rough=.14,arch=None):
        nonlocal c
        xs,hs=zip(*points);y=np.interp(deg,xs,hs,left=-8.,right=-8.)
        edge=np.sin(deg*1.41+layer)+.43*np.sin(deg*3.41-layer)+.17*np.sin(deg*9.3)
        y+=rough*edge
        m=smooth((y-vdeg)/.115+.5)*smooth((vdeg+.3)/.22)
        if arch:
            cx,cy,rx,ry=arch
            inside=((deg-cx)/rx)**2+((vdeg-cy)/ry)**2
            m*=smooth((inside-.8)/.25)
        pigment=np.clip(.5+.18*np.sin(deg*.36+vdeg*.64)+.22*np.sin(deg*1.1-vdeg*.7),0,1)
        high=np.array(tint,dtype=float);low=high-np.array([6,7,8])
        rock=mix(srgb(low),srgb(high),pigment)
        if layer==2:
            depth=np.maximum(y-vdeg,0)
            terraces=.5+.5*np.sin(vdeg*6.4+.68*np.sin(deg*1.7)+.62*np.cos(deg*3.1+vdeg*.52))
            crevice=smooth((terraces-.7)/.3)*smooth(depth/.25)*np.exp(-depth/4.5)
            rock=mix(rock,srgb([108,140,132]),.37*crevice)
            capline=(1-smooth(depth/.38))
            rock=mix(rock,srgb([116,148,139]),.65*capline)
        c=mix(c,rock,m)
    coast([(-105,0),(-90,2),(-74,1),(-68,4),(-60,5),(-54,6),(-48,11),(-45,10.8),(-42,10.9),(-37,7.4),(-32,4),(-28,1.1),(-24,0)], [176,187,189],0)
    coast([(18,0),(24,.7),(29,.5),(33,1.7),(39,2.5),(48,1.8),(56,1),(62,0)],[181,192,192],1)
    coast([(-112,0),(-103,1.8),(-89,3.8),(-75,5.3),(-69,4.7),(-62,7.2),(-59,7.6),(-56,6),(-52,5.8),(-48,7),(-45,9.3),(-43,10.2),(-41,9.1),(-38,7.4),(-37,5.8),(-34,4.0),(-32,2.1),(-30,.9),(-29,0)],[145,162,164],2)
    coast([(-30,0),(-28,.8),(-27.7,1.55),(-26.0,1.6),(-24.4,1),(-23.3,.55),(-22,0)],[151,167,169],3,.039,(-26,.20,.77,.53))
    coast([(32,0),(34,.5),(35,1.3),(38,1.55),(40,3.2),(43,3.5),(46,2.5),(48,1.8),(51,2.1),(54,.8),(58,0)],[157,175,177],4,.085)
    coast([(81,0),(88,1.7),(102,2.7),(120,3.9),(140,2.1),(159,4),(178,2),(180,2)],[150,168,173],5)
    under=smooth((-el-.003)/.042)
    c=mix(c,srgb([104,151,154]),under*.85)
    c+=rng.normal(0,.35/255,c.shape)
    im=Image.fromarray((sat(c)*255+.5).astype('uint8'))
    # Painterly headland scrub and palms: absolute angular sizes keep these distant,
    # leaving a large main sea window. Draw into the sky only, never the walkable strip.
    bounds=(int(W*(.5-52/360)),int(H*(.5-19/180)),int(W*(.5-27/360)),int(H*(.5-1/180)))
    crop=im.crop(bounds); scale=3; crop=crop.resize((crop.width*scale,crop.height*scale),Image.Resampling.BICUBIC)
    dr=ImageDraw.Draw(crop); r=random.Random(520)
    ridge=[(-52,5.8),(-48,7),(-45,9.3),(-43,10.2),(-41,9.1),(-38,7.4),(-37,5.8),(-34,4.),(-32,2.1),(-30,.9)]
    ax,ay=zip(*ridge)
    def height(a):
        return np.interp(a,ax,ay)+.14*(math.sin(a*1.41+2)+.43*math.sin(a*3.41-2)+.17*math.sin(a*9.3))
    def xy(x,y):return ((W*(.5+x/360)-bounds[0])*scale,(H*(.5-y/180)-bounds[1])*scale)
    def tree(x,h,lean):
        y=height(x)-.085
        topx=x+lean*h
        col=r.choice([(118,143,136),(117,145,136),(124,149,139)])
        dr.line([xy(x+lean*h*t*t,y+h*t) for t in np.linspace(0,1,7)],fill=col,width=max(1,round(scale*h*.58)))
        for j in range(8):
            f=(j%4)/3;s=1 if j<4 else -1
            L=h*(.68-.28*f);rise=h*(.10+.12*f);droop=h*(.27-.18*f)
            pts=[]
            for t in np.linspace(0,1,8):
                pts.append(xy(topx+s*L*t,y+h+rise*math.sin(math.pi*t)-droop*t*t))
            dr.line(pts,fill=col,width=max(2,round(scale*h*.43)))
    for i in range(70):
        x=r.uniform(-47.5,-32);y=height(x)-.09;base=xy(x,y);rr=r.uniform(.10,.29)*W/360*scale
        dr.ellipse([base[0]-rr*1.55,base[1]-rr*.7,base[0]+rr*1.55,base[1]+rr*.8],fill=r.choice([(126,151,142),(132,155,146),(137,159,149)]))
    for x,h,l in [(-45.2,1.7,.12),(-44.5,2.3,-.24),(-41.05,1.71,-.06),(-39.25,2.35,.20),(-38.46,1.55,-.24),(-36.27,1.75,-.10),(-35.55,1.16,.19),(-34.54,.81,-.19)]:
        tree(x,h,l)
    im.paste(crop.resize((bounds[2]-bounds[0],bounds[3]-bounds[1]),Image.Resampling.LANCZOS),bounds)
    im.save(OUT/'horizon.jpg',quality=90,subsampling=0,optimize=True)
def sand():
    n=256; rnd=np.random.default_rng(849)
    fine=rnd.normal(size=(n,n));ax=np.arange(n)*np.pi*2/n
    xx,zz=np.meshgrid(ax,ax)
    broad=gaussian_filter(rnd.normal(size=(n,n)),12,mode="wrap")
    broad=broad/(broad.std()+1e-8)
    d=xx*1+zz*6+.85*np.sin(xx+1.15*np.sin(zz))+.70*np.sin(xx*2+zz)+.24*broad
    ripple=np.sin(d)*.35+np.sin(d*2+.3)*.10
    grain=np.clip(.5+fine*.105+.035*broad,0,1)
    tone=np.clip(.5+ripple,0,1)
    Image.fromarray((np.stack((grain,tone,.5+.13*np.clip(broad,-3,3)),axis=2)*255).astype('uint8')).save(OUT/"grain.png",optimize=True)
if __name__=="__main__":sky();sand()
