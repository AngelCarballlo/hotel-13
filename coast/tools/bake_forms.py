"""Generate batched original coastline sculptures and salt/wind vegetation (glTF, no external assets)."""
from pathlib import Path
import math, random, json, struct
import numpy as np
from math import sin,cos,pi
OUT=Path(__file__).resolve().parents[1]/"assets"; OUT.mkdir(exist_ok=True)
rng=random.Random(9206)
v=lambda x,y,z:np.array((x,y,z),float)
def unit(a):
    n=np.linalg.norm(a);return a/max(n,.000001)
def bounded(a):return np.clip(a,0,1)
def color(hexcode,light=1):
    b=np.array([int(hexcode[i:i+2],16)/255 for i in (0,2,4)])
    b=bounded(b*light);b=np.where(b<.04045,b/12.92,((b+.055)/1.055)**2.4)
    return np.rint(b*255).astype('B')
def elevation(x,z):
    if z<0:return .29*z
    t=np.clip((z-28)/21,0,1); t=t*t*(3-2*t)
    return z*.07+t*(1.9+1.30*cos(.057*x+.032*z)+.80*sin(.045*x-.075*z)+.45*cos(.132*x-.052*z))
class Batch:
    def __init__(self):self.pos=[];self.nrm=[];self.col=[];self.uv=[]
    def tri(self,a,b,c,shade,dir=None,w=(0,0,0)):
        a,b,c=np.array(a),np.array(b),np.array(c)
        n=unit(np.cross(b-a,c-a))
        if np.linalg.norm(n)<.01:return
        if dir is not None and np.dot(n,dir)<0:
            b,c=c,b;w=w[0],w[2],w[1];n=-n
        self.pos.extend((a,b,c)); self.nrm.extend([n]*3); self.col.extend([(*shade,255)]*3);self.uv.extend((float(x),0) for x in w)
land=Batch();foliage=Batch()
def stone(x,z,rx,ry,rz,angle=0,base=None,green=False):
    """Undercut foot, erosion shelf, stratified brow and sloping crown."""
    n=rng.choice([8,9,10,12]); h=elevation(x,z) if base is None else base
    angles=[(i+rng.uniform(-.19,.19))*2*pi/n for i in range(n)]
    rr=[rng.uniform(.83,1.12) for _ in range(n)]
    radial=[v(rx*cos(a)*cos(angle)-rz*sin(a)*sin(angle),0,rx*cos(a)*sin(angle)+rz*sin(a)*cos(angle))*r for a,r in zip(angles,rr)]
    root=v(x,h-.16*ry,z)
    rocks=['767068','938370','968570','AC997E','B6A88D','B4A88D']
    ylevels=[-.12,.17,.48,.52,.79,1.01]
    rlevels=[.78,1.06,1.00,1.07,.91,.67]
    rands=[rng.uniform(-.075,.075) for _ in range(n)]
    rings=[]
    for j,(yy,scale) in enumerate(zip(ylevels,rlevels)):
        rings.append([root+p*scale+v(.10*yy*rx,ry*(yy+rands[i]*max(yy,.2)+.09*(p[0]/rx)*yy),-.13*yy*rz) for i,p in enumerate(radial)])
    for j in range(len(rings)-1):
        a,b=rings[j:j+2]
        for i in range(n):
            k=(i+1)%n; outward=radial[i]+radial[k]
            shade=color(rocks[j],rng.uniform(.93,1.06))
            land.tri(a[i],a[k],b[k],shade,outward)
            land.tri(a[i],b[k],b[i],shade,outward)
    cap=root+v(.1*rx,ry*1.04,-.10*rz)
    for i in range(n):
        land.tri(rings[-1][i],cap,rings[-1][(i+1)%n],color("84946B" if green else rocks[-1],rng.uniform(.96,1.035)),v(0,1,0))
def palm(x,z,height,tilt,heading,scale=1,about=0):
    root=v(x,elevation(x,z)-.06,z); axis=v(cos(heading),0,sin(heading)); cross=v(-sin(heading),0,cos(heading))
    L=height; lay=tilt>3.; R=.033*(min(8.5,L*tilt*.44) if lay else L)
    def path(t):return root+v(0,L*((1-np.exp(-4.2*t))/(1-np.exp(-4.2))+.037*sin(t*pi*2) if lay else t),0)+axis*L*tilt*(.13*t+.87*t**1.95)+cross*L*.040*sin(t*pi/1.2)
    ring_count=12 if L>=4 else 8
    n=7;last=None
    for j in range(ring_count+1):
        t=j/ring_count;rad=R*(1.44-.86*t+.75*np.exp(-t*16))*(1.025 if j%2==0 else .96)
        here=[path(t)+v(cos(i*2*pi/n+heading)*rad,0,sin(i*2*pi/n+heading)*rad) for i in range(n)]
        if last:
            for i in range(n):
                k=(i+1)%n;out=here[i]+here[k]-2*path(t)
                col=color('806B50' if j%3==0 else '947E61',.96+.06*cos(i*.9))
                land.tri(last[i],last[k],here[k],col,out);land.tri(last[i],here[k],here[i],col,out)
        last=here
    crown=path(1)
    nf=11 if L>=5.5 else 9
    for j in range(nf):
        a=about+heading+j*2.39996+rng.uniform(-.16,.16)
        d=v(cos(a),0,sin(a));side=v(-sin(a),0,cos(a))
        upper=(j%3==0)
        length=L*(1.72 if lay else 1.)*rng.uniform(.39,.58)*(1.02 if not upper else .84)
        lift=rng.uniform(.24,.42) if not upper else rng.uniform(.72,.93)
        droop=rng.uniform(.23,.48) if not upper else rng.uniform(.24,.43)
        lateral=rng.uniform(-.18,.18)
        hue=rng.choice(['72864C','647D4D','677E4C','7C8C50','879351','597849','5D8061'])
        if j==nf-1 and rng.random()<.54: hue='918451';droop=.65
        def frond(t):return crown+d*(length*t)+v(0,length*(lift*sin(t*pi*.90)-droop*t*t),0)+side*(lateral*length*t*t)
        seg=9 if L>4.5 else 7
        # A tapered fold-shaped rachis keeps the crown readable at medium distances.
        for k in range(seg):
            t=k/seg;q=(k+1)/seg;w=.047*length*(.12+max(.0,sin(pi*t))**.78);wn=.047*length*(.12+max(.0,sin(pi*q))**.78)
            st,ed=frond(t),frond(q)
            foliage.tri(st-side*w,ed-side*wn,st+side*w,color(hue,1.08),v(0,1,0),(t,q,t));foliage.tri(st+side*w,ed-side*wn,ed+side*wn,color(hue,1.04),v(0,1,0),(t,q,q))
        for k in range(seg):
            t=.055+.885*k/seg
            width=length*(.072+.18*sin(pi*(.07+.88*t)))*(1-.48*t)
            for s in [-1,1]:
                tr=t+(rng.random()-.5)*.032
                base=frond(tr)
                tip=base+side*s*width*rng.uniform(.83,1.11)+d*length*(.11+.041*tr)+v(0,-width*(.36+.38*tr),0)
                belly=(base+tip)*.5+v(0,.045*length*(1-tr),0)
                blade=length*(.032+.027*sin(t*pi))*(1-.38*t)
                e=belly-d*blade;f=belly+d*blade
                col=color(hue,rng.uniform(.88,1.06)); col2=np.minimum(col.astype('i')+3,255).astype('B')
                for A,B,C,co,ww in [(base,e,f,col,(tr,tr+.12,tr+.12)),(e,tip,f,col2,(tr+.12,tr+.25,tr+.12))]:
                    foliage.tri(A,B,C,co,v(0,1,0),ww)
def grass(x,z,radius,blades):
    base=v(x,elevation(x,z)-.04,z)
    for i in range(blades):
        a=rng.uniform(0,2*pi);d=v(cos(a),0,sin(a));side=v(-sin(a),0,cos(a));h=rng.uniform(.30,.85)*radius
        foot=base+d*radius*rng.uniform(.03,.38)
        middle=foot+v(0,.58*h,0)+d*.18*h;tip=foot+v(.2*h,h,0)+d*.55*h
        w=radius*rng.uniform(.027,.075)
        shade=color(rng.choice(['708757','82915E','A4A261','A9A16B','76875D']),rng.uniform(.85,1.04))
        foliage.tri(foot-side*w*.5,foot+side*w*.5,middle+side*w,shade,v(0,1,0),(0,0,.35))
        foliage.tri(foot-side*w*.5,middle+side*w,middle-side*w,shade,v(0,1,0),(0,.35,.35))
        foliage.tri(middle-side*w,middle+side*w,tip,shade,v(0,1,0),(.35,.35,1))
def cluster(cx,cz,count):
    for _ in range(count):
        radius=rng.uniform(.30,2.5)
        x=cx+rng.gauss(0,3.8);z=cz+rng.gauss(0,2)
        stone(x,z,radius,radius*rng.uniform(.38,.72),radius*rng.uniform(.52,1.15),rng.uniform(-1,1))
def build():
    # The sand walk line/paddle lane remains open. Rocky flanks frame it from the lineup.
    for sign,ax,az in [(-1,56,17),(1,84,21)]:
        for i in range(13):
            x=sign*(ax+i*2.7+rng.uniform(-4,4));z=az+5*sin(i*.36)+rng.uniform(-6,4)
            w=rng.uniform(3.2,6.6);stone(x,z,w,w*rng.uniform(.55,.98),w*rng.uniform(.55,.91),.25*i,green=i%4==0)
        cluster(sign*(ax-5),az-3,13)
    for x,z,h,k,a in [(-35,17,7.6,.41,-1.1),(-36,19,6.4,.19,1.4),(-32,21,4.9,.27,-2),(-48,25,7.3,.22,.52),(-56,27,6.1,.10,-1),(36,17,7.8,.40,-2.14),(39,18.5,6.3,.16,.3),(36,22.7,4.1,.28,1.),(50,27,6.5,.20,-1.4),(-12,39,7.3,.30,.6),(-16,41,6,.22,-.8),(7.2,43,4.6,.24,-1.1),(10,46,6.8,.19,2.5),(24,38,5.6,.33,1.8),(-71,41,5.8,.26,2),(75,43,7.0,.22,1.7)]:
        palm(x,z,h,k,a,about=rng.random()*2*pi)
    # A salt-pruned, low-leaning palm rises from the dune toe outside the walk lane.
    # The trunk rises before bending seaward: there is overhead clearance throughout the walk lane.
    palm(-10.2,18.3,3.55,5.6,-1.43,about=4.2)
    palm(-12.2,20.0,6.6,.71,-1.51,about=1.1)
    # Patches follow the dune toe instead of a uniform scatter.
    for cx,cz,n in [(-55,18,17),(-36,22,12),(37,23,17),(55,23,13),(24,32,14),(-10,36,13),(8,40,15),(-25,29,12),(29,27,10),(-80,31,9),(83,27,10)]:
        for i in range(n):
            xx=cx+rng.gauss(0,2.9);zz=cz+rng.gauss(0,1.4)
            grass(xx,zz,rng.uniform(.36,1.15),rng.randint(6,10))
    for cx,cz,n in [(22,21,9),(-26,18,11),(3,34,8)]:
        for _ in range(n):
            x=cx+rng.gauss(0,1.9);z=cz+rng.gauss(0,.72);s=rng.uniform(.08,.32)
            stone(x,z,s,s*.49,s*.71,rng.random()*pi)
def pack():
    d={'asset':{'version':'2.0','generator':'Gherkin Games / hand-defined coastal forms'},'scene':0,'scenes':[{'nodes':[0,1]}],'nodes':[],'meshes':[],'buffers':[],'bufferViews':[],'accessors':[]}
    data=bytearray()
    for j,(batch,name) in enumerate([(land,"Strata"),(foliage,"Windfield")]):
        attrs={}
        for attr,seq,dt,comp,kind in [('POSITION',batch.pos,'<f4',5126,'VEC3'),('NORMAL',batch.nrm,'<f4',5126,'VEC3'),('COLOR_0',batch.col,'B',5121,'VEC4'),('TEXCOORD_0',batch.uv,'<f4',5126,'VEC2')]:
            a=np.asarray(seq,dtype=dt);i=len(d['bufferViews']);buf=a.tobytes()
            d['bufferViews'].append({'buffer':0,'byteOffset':len(data),'byteLength':len(buf),'target':34962})
            data.extend(buf);data.extend(b'\0'*(-len(data)%4))
            ac={'bufferView':i,'componentType':comp,'count':len(a),'type':kind}
            if attr=='POSITION':ac.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
            if attr=='COLOR_0':ac['normalized']=True
            attrs[attr]=len(d['accessors']);d['accessors'].append(ac)
        d['nodes'].append({'name':name,'mesh':j});d['meshes'].append({'name':name,'primitives':[{'attributes':attrs,'mode':4}]})
    d['buffers'].append({'byteLength':len(data)})
    js=json.dumps(d,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    (OUT/'strand.glb').write_bytes(struct.pack('<III',0x46546c67,2,12+8+len(js)+8+len(data))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(data),0x004e4942)+data)
    print("Batched triangles:",len(land.pos)//3,len(foliage.pos)//3)
if __name__=="__main__":build();pack()
