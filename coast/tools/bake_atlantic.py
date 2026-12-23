"""Bake the playable coast's distant mountains and cumulus in a single panorama.
Only numpy, scipy and Pillow are used offline; there is no runtime terrain/cloud pass.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from PIL import Image, ImageDraw
W,H = 2560,1280
rng=np.random.default_rng(31278)
sat=lambda t:np.clip(t,0.,1.)
def blend(a,b,t): return a+(b-a)*t[...,None]
def rgb(s):return np.array(list(bytes.fromhex(s)),dtype=np.float32)
def smooth(t):return sat(t)**2*(3.-2.*sat(t))
grids=[rng.uniform(-1,1,(128,256)).astype('f') for i in range(5)]
def noise(x,z,scale,octave=0):
    x,z=np.broadcast_arrays(x,z)
    return map_coordinates(grids[octave],[z*scale,x*scale],order=1,mode='grid-wrap',prefilter=False)
def fbm(x,z,scale):return noise(x,z,scale)*.63+noise(x,z,scale*2.7,1)*.27+noise(x,z,scale*6.7,2)*.10
az=(np.arange(W)+.5)*360/W-180
el=90-(np.arange(H)+.5)*180/H
x,y=np.meshgrid(az,el)
sun=np.array([-14.95,16.10])
alt=sat(y/90)
sky=blend(rgb('c9dedf'),rgb('23557f'),alt**.43)
sky=blend(sky,rgb('77adc4'),.23*np.exp(-((y-10)/13)**2))
dist=np.sqrt(((x-sun[0])*np.cos(np.radians(y)))**2+(y-sun[1])**2)
sky=blend(sky,rgb('ffe7bf'),.94*np.exp(-(dist/16)**1.43))
angle=np.arctan2(y-sun[1],x-sun[0])
rays=.11*sat(np.cos(8*angle+noise(x,y,.10))+.5)*np.exp(-dist/12)
sky=blend(sky,rgb('fff1d2'),rays)
for a in [(.65,1.9),(1.,.51)]:sky=blend(sky,rgb('fff9da'),a[0]*np.exp(-(dist/a[1])**2))
# Wind shears a few high, backlit ice streamers away from the sun.
# Broad, low-contrast strokes leave blue sky and the sea horizon open.
dx=(x-sun[0]+180.)%360.-180.; dy=y-sun[1]
veil=smooth((dy+3.)/13.)*np.exp(-((dy-18.)/23.)**2-((dx-12.)/41.)**2)
filaments=smooth((fbm(dx*.11-.080*dy+.34*np.sin(dy*.11), dy*.11-.17*dx, .94)+.26)/.90)
sky=blend(sky,rgb('fff1da'),.28*veil*filaments)
# Sculpt each cloud from a set of irregular turrets. Rim faces the same sun
# that lights the waves; silhouette and soft shadow are baked, not billboards.
clouds=[(-173,12,14,4),(-143,20,20,8),(-108,10,19,4),(-81,23,27,9),
        (-55,18,23,5),(-35,10,8,2.4),(-5,6.8,7.3,2.5),
        (13,13,16,6),(37,10,8,2.6),(57,21,23,8),(94,13,13,4),
        (128,20,18,5),(157,10,13,4)]
for cx,base,w,h in clouds:
    iy=np.where((el>base-.23*h)&(el<base+1.6*h))[0]; ix=np.where(np.abs(az-cx)<w*.74)[0]
    idx=np.ix_(iy,ix); xx=(x[idx]-cx)/w; yy=(y[idx]-base)/h
    turb=fbm(x[idx],y[idx],2.2); body=np.full(xx.shape,-1.)
    for k in range(12):
        u=(k+.5)/12*1.12-.56+rng.uniform(-.04,.04)
        env=max(.12,1-(abs(u)/.60)**1.65)
        cy=rng.uniform(.15,.55)*env; ry=rng.uniform(.26,.65)*env+.09; rx=rng.uniform(.10,.19)
        v=1-((xx-u)/rx)**2-((yy-cy)/ry)**2
        # Smooth maximum joins towers instead of leaving circular outlines.
        body=np.maximum(body,v)+.12*sat(1-abs(body-v)/.48)**2
    body+=.18*turb
    under=yy+.12+.085*noise(x[idx],y[idx],.64)
    alpha=smooth((body+.015)*6)*smooth(under*13)
    front=np.sqrt(np.maximum(body,0.)); gy,gx=np.gradient(gaussian_filter(front,1.45))
    face=sat(.31+3.1*gy-np.sign(sun[0]-cx)*2.45*gx+.56*yy+.10*turb)
    cloud=blend(rgb('8293a4'),rgb('fff3db'),face)
    rim=(1-smooth(body*2.7))*smooth(yy*1.75)*.83
    cloud=blend(cloud,rgb('fff2da'),rim); sky[idx]=blend(sky[idx],cloud,gaussian_filter(alpha,.7)*.95)
# Render folded ridgelines at successive distances. Real depth ordering makes
# the landfall asymmetric in either direction. No separate objects in the game.
theta=np.radians(az)
centres=[(-62,14,32),(-42,8,23),(-84,10,15),(-13,3,6.8),
         (67,15,28),(91,10,16),(132,15,21),(-156,12,22)]
# Softer blue ridge behind the green capes, separated by a marine haze.
rear=np.zeros_like(az)
for cx,w,h in [(-79,33,17),(104,27,18),(157,22,13),(-156,24,13)]:
    da=(az-cx+180.)%360.-180.
    rear+=h*np.exp(-((da/w)**2))* (.78+.12*np.cos(np.radians(az*13.))+.11*np.sin(np.radians(az*25.)))
backmask=smooth((rear[None,:]-y)*4.)*smooth(rear[None,:]/2.)*smooth((y+.1)*5)
sky=blend(sky,blend(rgb('b8cace'),rgb('839eac'),sat(y/14)),backmask*.90)
def soft_noise(x,z,frequency,i):
    a=x*frequency; b=z*frequency; k=np.floor(a).astype(int); j=np.floor(b).astype(int)
    u=smooth(a-k); v=smooth(b-j); grid=grids[i]
    n=lambda dy,dx:grid[(j+dy)%128,(k+dx)%256]
    return (n(0,0)*(1-u)+n(0,1)*u)*(1-v)+(n(1,0)*(1-u)+n(1,1)*u)*v
def hills(azimuth,rad):
    amplitude=0.
    for cx,sigma,height in centres:
        dist=(azimuth-cx+180)%360-180
        amplitude+=height*np.exp(-(dist/sigma)**2*.67)
    # Ocean between player and headland. Valley floors retain softened ridges,
    # high slopes cut into the sun produce a stronger solid edge.
    bx=rad*np.sin(np.radians(azimuth)); bz=rad*np.cos(np.radians(azimuth))
    weather=soft_noise(bx,bz,.42,0)*.68+soft_noise(bx,bz,1.03,1)*.25+soft_noise(bx,bz,2.38,2)*.07; fold=soft_noise(bx,bz,.84,3)
    teeth=.60+.27*(1-np.sqrt(fold*fold+.008))**2+.35*weather
    profile=np.exp(-((rad-19.-1.9*weather)/5.8)**2)
    return amplitude*profile*teeth*smooth((rad-4.)/6)
limit=np.zeros(W,dtype=int)+np.searchsorted(-el,0.)
for r in np.linspace(4,32,396):
    h=hills(az,r)
    # Project actual distance: the central ridge covers a little over 20°.
    a=np.degrees(np.arctan2(h*.32,r))
    cut=np.clip(np.searchsorted(-el,-a),0,H)
    cols=np.flatnonzero(cut<limit)
    if not len(cols):continue
    ht=h[cols]; ax=az[cols]
    depth_slope=(hills(ax,r+.08)-hills(ax,r-.08))/.16
    side_slope=(hills(ax+.16,r)-hills(ax-.16,r))/(r*.32*np.pi/180)
    sunward=np.sin(np.radians(sun[0]-ax))
    facing=(.72*side_slope*sunward-.35*depth_slope+.75)/np.sqrt(1+.26*side_slope**2+.22*depth_slope**2)
    lit=smooth((facing+.36)/1.7)
    pigment=blend(rgb('1e494a'),rgb('7d9a59'),lit)
    bare=smooth((abs(side_slope)+abs(depth_slope)-4.)/4)*smooth((ht-6)/12)
    pigment=blend(pigment,blend(rgb('536471'),rgb('bcb59a'),lit),bare*.29)
    pigment=blend(pigment,rgb('aec4c1'),sat((r-10)/25)*.46+sat(1-ht/4)*.11)
    for k,c in enumerate(cols): sky[cut[c]:limit[c],c]=pigment[k]
    limit[cols]=cut[cols]
sky[y<-.12]=rgb('a7c0c1')
im=Image.fromarray(np.uint8(np.clip(sky,0,255)+.5))
# Stone beacon stands on the low headland. Its silhouette remains recognizable
# in profile in muted mode, without signage or a gameplay waypoint.
dr=ImageDraw.Draw(im); col=np.argmin(abs(az+13.4)); base=int(limit[col])+2
dr.polygon([(col-4,base),(col-2,base-15),(col+2,base-15),(col+4,base)],fill='#e9dfc6')
dr.polygon([(col+1,base-15),(col+2,base-15),(col+4,base),(col+1,base)],fill='#aaaea6')
dr.rectangle((col-2,base-18,col+2,base-15),fill='#854f46')
dr.polygon([(col-3,base-18),(col,base-21),(col+3,base-18)],fill='#67525a')
# Pack only sky plus a narrow under-horizon gutter. The submerged sky is flat.
im = im.crop((0,0,W,H//2+8))
im.save(Path(__file__).resolve().parents[1]/'linea/atlantic.jpg',quality=90,optimize=True,subsampling=0)
