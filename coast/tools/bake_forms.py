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
    def tri(self,a,b,c,shade,dir=None,w=(0,0,0), normals=None, pigments=None):
        a,b,c=np.array(a),np.array(b),np.array(c)
        n=unit(np.cross(b-a,c-a))
        if np.linalg.norm(n)<.01:return
        if dir is not None and np.dot(n,dir)<0:
            b,c=c,b;w=w[0],w[2],w[1];n=-n
            if normals is not None: normals=(normals[0],normals[2],normals[1])
            if pigments is not None: pigments=(pigments[0],pigments[2],pigments[1])
        self.pos.extend((a,b,c)); self.nrm.extend([n]*3 if normals is None else normals)
        self.col.extend([(*shade,255)]*3 if pigments is None else [(*k,255) for k in pigments])
        self.uv.extend((float(x),0) for x in w)
    def patch(self, rows, normals, colors, weights, wrap=False):
        width=len(rows[0])
        for i in range(len(rows)-1):
            for j in range(width if wrap else width-1):
                k=(j+1)%width
                for points in (((i,j),(i+1,j),(i+1,k)), ((i,j),(i+1,k),(i,k))):
                    ps=[rows[a][b] for a,b in points]
                    ns=[normals[a][b] for a,b in points]
                    cs=[colors[a][b] for a,b in points]
                    ws=[weights[a][b] for a,b in points]
                    self.tri(*ps,cs[0],sum(ns),ws,ns,cs)
land=Batch();foliage=Batch()
def stone(x,z,rx,ry,rz,angle=0,base=None,green=False):
    """Undercut foot, erosion shelf, stratified brow and sloping crown."""
    n=rng.choice([8,9,10,12]); h=elevation(x,z) if base is None else base
    angles=[(i+rng.uniform(-.19,.19))*2*pi/n for i in range(n)]
    rr=[rng.uniform(.83,1.12) for _ in range(n)]
    radial=[v(rx*cos(a)*cos(angle)-rz*sin(a)*sin(angle),0,rx*cos(a)*sin(angle)+rz*sin(a)*cos(angle))*r for a,r in zip(angles,rr)]
    root=v(x,h-.16*ry,z)
    rocks=['827667','93836D','A18E76','A6957E','B4A489','BAAD95']
    ylevels=[-.12,.17,.48,.52,.79,1.01]
    rlevels=[.78,1.06,1.00,1.07,.91,.67]
    rands=[rng.uniform(-.075,.075) for _ in range(n)]
    rings=[]
    for j,(yy,scale) in enumerate(zip(ylevels,rlevels)):
        rings.append([root+p*scale+v(.10*yy*rx,ry*(yy+rands[i]*max(yy,.2)+.09*(p[0]/rx)*yy),-.13*yy*rz) for i,p in enumerate(radial)])
    cap=root+v(.1*rx,ry*1.04,-.10*rz)
    old_n=n
    if max(rx,rz)>=2.8:
        # Keep the wet foot 1:1 (the extra points subdivide edges exactly);
        # Laplacian-round only the visible shoulder and bevel the top lip.
        # Crown height and the grounded footprint are unchanged.
        max_height=max(cap[1],max(p[1] for ring in rings for p in ring))
        cap[1]=max_height
        adjusted=[]
        for j,ring in enumerate(rings):
            upper=max(0.,(j-1)/4)
            quarter=[]
            for i,here in enumerate(ring):
                before,after=ring[(i-1)%n],ring[(i+1)%n]
                crown_bias=.08+.15*upper
                p=.18*upper*(before+after)+(1.-.36*upper)*here
                shoulder=p*(1-crown_bias*upper)+cap*(crown_bias*upper)
                shoulder[1]=p[1]-.12*ry*upper**2
                quarter.append(shoulder)
            # Do not expand any footprint; the new points are bounded by the
            # same broad outer shoulder of the original stone.
            refined=[]
            for i,here in enumerate(quarter):
                refined.append(here)
                if i%2!=0:continue
                after=quarter[(i+1)%n]
                mid=(here+after)*.5
                if j>1:
                    mid+=.04*upper*(here+after-quarter[(i-1)%n]-quarter[(i+2)%n])
                refined.append(mid)
            adjusted.append(refined)
        new_axes=[];new_angles=[]
        for i,here in enumerate(radial):
            new_axes.append(here)
            new_angles.append(angles[i])
            if i%2==0:
                new_axes.append((here+radial[(i+1)%n])*.5)
                new_angles.append(angles[i]+pi/n)
        radial=new_axes
        angles=new_angles
        rings=adjusted
        n=len(radial)
    shades=[]; vectors=[]
    for j,ring in enumerate(rings):
        nr=[]; cs=[]
        for i in range(n):
            outward=radial[i]
            across=ring[(i+1)%n]-ring[(i-1)%n]
            vertical=rings[min(j+1,len(rings)-1)][i]-rings[max(j-1,0)][i]
            normal=unit(np.cross(vertical,across))
            if np.dot(normal,outward)<0:normal=-normal
            if j==len(rings)-1:
                normal=unit(.53*normal+.47*v(0,1,0))
            nr.append(normal)
            pigment='82916E' if green and j==len(rings)-1 else rocks[j]
            cs.append(color(pigment,.98+.032*cos(angles[i]+.5)+.016*sin(angles[i]*2)))
        vectors.append(nr); shades.append(cs)
    # Keep the exact terrain positions and seeded random sequence used for
    # nearby props. Soften faceted paint/normals consistently.
    for j in range(len(rings)-1):
        a,b=rings[j:j+2]
        for i in range(n):
            k=(i+1)%n; outward=radial[i]+radial[k]
            if i<old_n:rng.uniform(.93,1.06)
            shade=shades[j][i]
            land.tri(a[i],a[k],b[k],shade,outward,normals=(vectors[j][i],vectors[j][k],vectors[j+1][k]),
                     pigments=(shade,shades[j][k],shades[j+1][k]))
            land.tri(a[i],b[k],b[i],shade,outward,normals=(vectors[j][i],vectors[j+1][k],vectors[j+1][i]),
                     pigments=(shade,shades[j+1][k],shades[j+1][i]))
    center=color('83916B' if green else rocks[-1],1.035)
    for i in range(n):
        k=(i+1)%n
        if i<old_n:rng.uniform(.96,1.035)
        land.tri(rings[-1][i],cap,rings[-1][k],center,v(0,1,0),
                 normals=(vectors[-1][i],v(0,1,0),vectors[-1][k]),pigments=(shades[-1][i],center,shades[-1][k]))
def palm(x,z,height,tilt,heading,scale=1,about=0):
    root=v(x,elevation(x,z)-.06,z); axis=v(cos(heading),0,sin(heading)); cross=v(-sin(heading),0,cos(heading))
    L=height; lay=tilt>3.; R=.033*(min(8.5,L*tilt*.44) if lay else L)
    def path(t):return root+v(0,L*((1-np.exp(-4.2*t))/(1-np.exp(-4.2))+.037*sin(t*pi*2) if lay else t),0)+axis*L*tilt*(.13*t+.87*t**1.95)+cross*L*.040*sin(t*pi/1.2)
    ring_count=14 if lay else 8
    n=9 if lay else 7
    rows,normals,colors,weights=[],[],[],[]
    for j in range(ring_count+1):
        t=j/ring_count
        center=path(t)
        tangent=unit(path(min(1,t+.01))-path(max(0,t-.01)))
        along=unit(cross-np.dot(cross,tangent)*tangent)
        beside=unit(np.cross(tangent,along))
        radial=[along*cos(i*2*pi/n)+beside*sin(i*2*pi/n) for i in range(n)]
        rad=R*(1.34-.72*t+.65*np.exp(-t*16)+.09*t**11)
        rows.append([center+rad*k for k in radial])
        normals.append(radial)
        colors.append([color('AE8A63',.84+.13*t+.042*cos(i*2*pi/n)+.03*cos(t*pi*8)) for i in range(n)])
        weights.append([0.]*n)
    land.patch(rows,normals,colors,weights,True)
    crown=path(1)
    nf=9 if L>=5.5 or lay else 7
    # Long, rolled leaf ribbons, shaped in cross section rather than a pile of
    # flat triangles. Interrupted edges suggest paired leaflets without noise.
    for j in range(nf):
        a=about+heading+j*2.39996+rng.uniform(-.13,.13)
        d=v(cos(a),0,sin(a));side=v(-sin(a),0,cos(a))
        upper=(j%3==0)
        length=L*(1.52 if lay else 1.)*rng.uniform(.43,.58)*(.83 if upper else 1.)
        lift=rng.uniform(.25,.34) if not upper else rng.uniform(.53,.67)
        drop=rng.uniform(.29,.48) if not upper else rng.uniform(.14,.26)
        lateral=rng.uniform(-.14,.14)
        hue=['54855A','5F925F','6D9A61','497955','7C9C62'][j%5]
        def leaf(t,u):
            waist=max(.003,sin(pi*t))**.81
            split=(.98-.20*(.5+.5*cos(t*8*pi+.8*u))**5)
            w=length*.159*waist*(1.05-.35*t)
            offset=w*u*split if abs(u)>.5 else w*u
            return crown+d*(length*t+w*abs(u)*.37)+side*(lateral*length*t*t+offset)+v(
                0,length*(lift*sin(t*pi*.89)-drop*t*t)-w*(.36+.36*t)*u*u,0)
        rows,normals,colors,weights=[],[],[],[]
        steps=11 if lay else (8 if L>5 else 7)
        for k in range(steps+1):
            t=k/steps; us=(-1.,0.,1.)
            rows.append([leaf(t,u) for u in us])
            normals.append([unit(np.cross(leaf(t+0.001,u)-leaf(t-0.001,u),leaf(t,u+.001)-leaf(t,u-.001))) for u in us])
            normals[-1]=[n if n[1]>=0 else -n for n in normals[-1]]
            colors.append([color(hue,.78+.19*min(1,t*3)+.09*(1-u*u)+.07*u) for u in us])
            weights.append([t]*len(us))
        foliage.patch(rows,normals,colors,weights)
def grass(x,z,radius,blades):
    base=v(x,elevation(x,z)-.04,z)
    for i in range(blades):
        a=rng.uniform(0,2*pi);d=v(cos(a),0,sin(a));side=v(-sin(a),0,cos(a));h=rng.uniform(.30,.85)*radius
        foot=base+d*radius*rng.uniform(.03,.38)
        middle=foot+v(0,.58*h,0)+d*.18*h;tip=foot+v(.2*h,h,0)+d*.55*h
        w=radius*rng.uniform(.027,.075)
        shade=rng.choice(['647852','6A7E54','7F895A','8D8E5E','6B825E'])
        variation=rng.uniform(.85,1.04)
        # Keep the existing dune silhouette and deterministic scatter, but
        # skip fine central blades that collapse into visual noise at distance.
        if i%4==3:continue
        w*=1.24
        low=color(shade,.87+.08*variation); mid=color(shade,.94+.08*variation); gold=color(shade,1.12)
        nr=unit(v(0,.82,0)-d*.52)
        nm=unit(v(0,.93,0)-d*.38)
        nt=unit(v(0,.98,0)-d*.15)
        foliage.tri(foot-side*w*.5,foot+side*w*.5,middle+side*w,low,v(0,1,0),(0,0,.35),
                    (nr,nr,nm),(low,low,mid))
        foliage.tri(foot-side*w*.5,middle+side*w,middle-side*w,low,v(0,1,0),(0,.35,.35),
                    (nr,nm,nm),(low,mid,mid))
        foliage.tri(middle-side*w,middle+side*w,tip,mid,v(0,1,0),(.35,.35,1),
                    (nm,nm,nt),(mid,mid,gold))
def cluster(cx,cz,count):
    for _ in range(count):
        radius=rng.uniform(.30,2.5)
        x=cx+rng.gauss(0,3.8);z=cz+rng.gauss(0,2)
        stone(x,z,radius,radius*rng.uniform(.38,.72),radius*rng.uniform(.52,1.15),rng.uniform(-1,1))
def windsock(x,z):
    # A single landward reference visible from the break. Pigment and flutter
    # ride the two existing coastline batches; there is no extra draw or collider.
    base=v(x,elevation(x,z)-.12,z); top=base+v(0,5.6,0)
    for i in range(6):
        a,b=i*pi/3,(i+1)*pi/3
        lo=v(.095*cos(a),0,.095*sin(a)); hi=v(.095*cos(b),0,.095*sin(b))
        shade=color('9A795A',.94+.08*cos(a))
        land.tri(base+lo,base+hi,top+hi*.7,shade,lo)
        land.tri(base+lo,top+hi*.7,top+lo*.7,shade,lo)
    # The cuff stays pinned to the pole; the narrow tail takes the existing
    # tip-weighted wind. Hard colour boundaries keep the stripes legible at sea.
    axis=unit(v(1,0,.24)); side=v(-axis[2],0,axis[0]); up=v(0,1,0)
    def ring(t,i):
        a=i*pi/3
        normal=up*cos(a)+side*sin(a)
        pos=top-up*(.34+.42*t*t)+axis*(2.9*t)+normal*(.36-.18*t)
        return pos,normal
    for band in range(5):
        ta,tb=band/5,(band+1)/5
        shade=color('C46742' if band%2==0 else 'ECE3CB')
        for i in range(6):
            a,na=ring(ta,i); b,nb=ring(ta,(i+1)%6)
            c,nc=ring(tb,(i+1)%6); d,nd=ring(tb,i)
            foliage.tri(a,b,c,shade,na+nb,(ta,ta,tb),(na,nb,nc))
            foliage.tri(a,c,d,shade,na+nb,(ta,tb,tb),(na,nc,nd))

def build():
    # The sand walk line/paddle lane remains open. Rocky flanks frame it from the lineup.
    for sign,ax,az in [(-1,56,17),(1,84,21)]:
        for i in range(13):
            x=sign*(ax+i*2.7+rng.uniform(-4,4));z=az+5*sin(i*.36)+rng.uniform(-6,4)
            w=rng.uniform(3.2,6.6);stone(x,z,w,w*rng.uniform(.55,.98),w*rng.uniform(.55,.91),.25*i,green=i%4==0)
        cluster(sign*(ax-5),az-3,13)
    for x,z,h,k,a in [(-35,17,7.6,.41,-1.1),(-36,19,6.4,.19,1.4),(-32,21,4.9,.27,-2),(-48,25,7.3,.22,.52),(-56,27,6.1,.10,-1),(36,17,7.8,.40,-2.14),(39,18.5,6.3,.16,.3),(36,22.7,4.1,.28,1.),(50,27,6.5,.20,-1.4),(-12,39,7.3,.30,.6),(-16,41,6,.22,-.8),(7.2,43,4.6,.24,-1.1),(10,46,6.8,.19,2.5),(24,38,5.6,.33,1.8),(-71,41,5.8,.26,2),(75,43,7.0,.22,1.7)]:
        palm(x,z,h,k,a,about=rng.random()*2*pi)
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
    windsock(18.5,15.)

def pack():
    d={'asset':{'version':'2.0','generator':'Gherkin Games / hand-defined coastal forms'},'scene':0,'scenes':[{'nodes':[0,1]}],'nodes':[],'meshes':[],'buffers':[],'bufferViews':[],'accessors':[]}
    data=bytearray()
    for j,(batch,name) in enumerate([(land,"Strata"),(foliage,"Windfield")]):
        attrs={}
        vertices=[]; indices=[]; seen={}
        for i,vertex in enumerate(zip(batch.pos,batch.nrm,batch.col,batch.uv)):
            key=tuple(tuple(a) for a in vertex)
            if key not in seen:
                seen[key]=len(vertices)
                vertices.append(vertex)
            indices.append(seen[key])
        pos,nrm,col,uv=zip(*vertices)
        for attr,seq,dt,comp,kind in [('POSITION',pos,'<f4',5126,'VEC3'),('NORMAL',nrm,'<f4',5126,'VEC3'),('COLOR_0',col,'B',5121,'VEC4'),('TEXCOORD_0',uv,'<f4',5126,'VEC2')]:
            a=np.asarray(seq,dtype=dt);i=len(d['bufferViews']);buf=a.tobytes()
            d['bufferViews'].append({'buffer':0,'byteOffset':len(data),'byteLength':len(buf),'target':34962})
            data.extend(buf);data.extend(b'\0'*(-len(data)%4))
            ac={'bufferView':i,'componentType':comp,'count':len(a),'type':kind}
            if attr=='POSITION':ac.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
            if attr=='COLOR_0':ac['normalized']=True
            attrs[attr]=len(d['accessors']);d['accessors'].append(ac)
        assert len(vertices)<65536
        buf=np.asarray(indices,dtype='<u2').tobytes()
        index_view=len(d['bufferViews'])
        d['bufferViews'].append({'buffer':0,'byteOffset':len(data),'byteLength':len(buf),'target':34963})
        data.extend(buf);data.extend(b'\0'*(-len(data)%4))
        index_accessor=len(d['accessors'])
        d['accessors'].append({'bufferView':index_view,'componentType':5123,'count':len(indices),'type':'SCALAR'})
        d['nodes'].append({'name':name,'mesh':j})
        d['meshes'].append({'name':name,'primitives':[{'attributes':attrs,'indices':index_accessor,'mode':4}]})
    d['buffers'].append({'byteLength':len(data)})
    js=json.dumps(d,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    (OUT/'strand.glb').write_bytes(struct.pack('<III',0x46546c67,2,12+8+len(js)+8+len(data))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(data),0x004e4942)+data)
    print("Batched triangles:",len(land.pos)//3,len(foliage.pos)//3)
if __name__=="__main__":build();pack()
