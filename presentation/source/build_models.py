"""Regenerate the original Lúa rider and Salitre shortboard. No dependencies or downloaded art.
Coordinates are metres, Y up, face/nose toward -Z; glTF joints carry translation-only bind poses.
"""
import json, math, struct
from pathlib import Path
PI=math.pi; TAU=2*PI
ROOT=Path(__file__).resolve().parents[1]
def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def mul(a,x): return tuple(v*x for v in a)
def length(a): return math.sqrt(sum(x*x for x in a))
def unit(a): return mul(a,1/max(1e-10,length(a)))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def blend(a,b,t): return add(mul(a,1-t),mul(b,t))
def sat(x):return max(0,min(1,x))
def mix_hex(a,b,t):
    return ''.join(f'{round(int(a[i:i+2],16)*(1-t)+int(b[i:i+2],16)*t):02x}' for i in (0,2,4))
def col(name):
    h=PALETTE.get(name,name)
    a=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(round((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4)*255) for x in a)+(255,)
PALETTE=dict(skin='C88962',warm='B67457',lip='925E50',hair='4A3830',strand='604437',lash='48372F',eye='493F30',sclera='BDA78C',
     soot='24373B',kelp='304B4C',rib='3C5A59',sleeve='BA5D40',clay='D06C48',sun='E59E57',gold='F1BD73',
     ink='233F48',rail='B85C43',cream='E8D9B3',foam='F7E7C3',honey='EDB167',string='A3794E',pad='344744',
     padedge='53615A',fin='9A5139')
J={}; P={}; ORDER=[]
# Tidepool neoprene, hand-dyed indigo; the pale oat binding stays readable against blue water.
PALETTE.update(soot='354954',kelp='416773',rib='7C9692',lagoon='548B94',
    glacier='8BB8AF',oat='F7DCAB',sleeve='AD4E39',clay='D87245',sun='EBA354',
    hair='352B34',strand='644A45',hairlight='826057',wax='FFF0CC',pinline='405F6B',
    brick='A24B40',deep='234650',gold='F1B95F',skin='BD9B89',warm='9D7669',lip='9B7269',sclera='CCBEAE',eye='544D3E')
def bone(n,p,v):
    P[n]=p; J[n]=v; ORDER.append(n)
bone('Hips',None,(0,.88,.015));bone('Spine','Hips',(0,1.015,.009));bone('Chest','Spine',(0,1.22,0))
bone('Neck','Chest',(0,1.456,.008));bone('Head','Neck',(0,1.531,0))
for s,x in [('L',-1),('R',1)]:
    bone('Collar'+s,'Chest',(x*.074,1.398,.004));bone('UpperArm'+s,'Collar'+s,(x*.187,1.405,.003));bone('ForeArm'+s,'UpperArm'+s,(x*.306,1.133,.008));bone('Hand'+s,'ForeArm'+s,(x*.378,.897,-.024))
    bone('UpperLeg'+s,'Hips',(x*.103,.88,.015));bone('Shin'+s,'UpperLeg'+s,(x*.108,.467,-.01));bone('Foot'+s,'Shin'+s,(x*.111,.092,.008))
def weights(pairs):
    return [(ORDER.index(k),v) for k,v in pairs if v>.00001]
def one(n): return weights([(n,1)])
def two(a,b,t):
    t=sat(t)
    return weights([(a,1-t),(b,t)])
def seq(y, anchors):
    if y<=anchors[0][0]:return one(anchors[0][1])
    for (a,na),(b,nb) in zip(anchors,anchors[1:]):
        if y<=b:return one(na) if na==nb else two(na,nb,(y-a)/(b-a))
    return one(anchors[-1][1])
class Geo:
    def __init__(self): self.pos=[];self.n=[];self.c=[];self.j=[];self.w=[];self.ix=[];self.ids={}
    def point(self,p,n,w,c):
        n=unit(n)
        k=(tuple(round(x,6) for x in p),tuple(round(x,5) for x in n),tuple((i,round(v,5)) for i,v in w),col(c))
        if k not in self.ids:
            self.ids[k]=len(self.pos);self.pos.append(p);self.n.append(n);self.c.append(k[-1])
            self.j.append(([i for i,v in w]+[0]*4)[:4]);self.w.append(([v for i,v in w]+[0.]*4)[:4])
        return self.ids[k]
    def face(self,points,c):
        p0,p1,p2=(v[0] for v in points[:3])
        if sum(x*y for x,y in zip(cross(sub(p1,p0),sub(p2,p0)),points[0][1]))<0: points=tuple(reversed(points))
        ids=[self.point(*v,c(v[0],v[1]) if callable(c) else c) for v in points]; self.ix.extend(ids[:3])
        if len(ids)==4:self.ix.extend((ids[0],ids[2],ids[3]))
    def lattice(self,pos,skin,paint,closed=True):
        ny,nx=len(pos),len(pos[0]);points=[]
        for i,row in enumerate(pos):
            q=[]
            for j,p in enumerate(row):
                dx=sub(row[(j+1)%nx],row[(j-1)%nx]) if closed else sub(row[min(j+1,nx-1)],row[max(j-1,0)])
                dy=sub(pos[min(i+1,ny-1)][j],pos[max(i-1,0)][j])
                n=unit(cross(dy,dx)); q.append((p,n,skin(i,j,p)))
            points.append(q)
        for i in range(ny-1):
            for j in range(nx if closed else nx-1):
                k=(j+1)%nx
                self.face((points[i][j],points[i+1][j],points[i+1][k],points[i][k]),paint(i,j))
        return points
def loft(g,rings,n,skin,color,distort=None,phase=0,samples=None):
    pos=[]
    for i,(cx,y,cz,rx,rz) in enumerate(rings):
        row=[]
        for j in range(n):
            t=samples[j] if samples else phase+TAU*j/n; p=(cx+rx*math.cos(t),y,cz+rz*math.sin(t))
            row.append(distort(i,j,t,p) if distort else p)
        pos.append(row)
    def paint(i,j):
        return color(i,j,phase+TAU*(j+.5)/n,(rings[i][1]+rings[i+1][1])/2) if callable(color) else color
    out=g.lattice(pos,lambda i,j,p:skin(p) if callable(skin) else one(skin),paint)
    for i,normal in [(0,(0,-1,0)),(-1,(0,1,0))]:
        c0=tuple(sum(v[0][a] for v in out[i])/n for a in range(3)); w=skin(c0) if callable(skin) else one(skin); center=(c0,normal,w)
        for j in range(n):
            a=out[i][j];b=out[i][(j+1)%n]
            g.face((center,(a[0],normal,a[2]),(b[0],normal,b[2])),paint(0 if i==0 else len(rings)-2,j))
    return out
def ell(g,c,r,b,color,n=12,lat=7,tilt=None):
    rows=[]
    for i in range(lat+1):
        a=-PI/2+.03+(PI-.06)*i/lat
        rows.append((c[0],c[1]+r[1]*math.sin(a),c[2],r[0]*math.cos(a),r[2]*math.cos(a)))
    def d(i,j,t,p):
        if not tilt:return p
        return (p[0]+(p[1]-c[1])*tilt[0],p[1],p[2]+(p[1]-c[1])*tilt[1])
    return loft(g,rows,n,b,color,d)
def along(g,centers,radii,b,color,n=9):
    # Closed tube around a curved centreline; normals supplied by local radial directions.
    rings=[]
    for i,c in enumerate(centers):
        t=unit(sub(centers[min(len(centers)-1,i+1)],centers[max(0,i-1)])); ref=(0,0,1) if abs(t[2])<.85 else (0,1,0)
        a=unit(cross(t,ref)); z=unit(cross(t,a)); ring=[]
        rx,rz=(radii[i],radii[i]) if isinstance(radii[i],(float,int)) else radii[i]
        for j in range(n):
            k=TAU*j/n; norm=unit(add(mul(a,math.cos(k)),mul(z,math.sin(k))));v=add(c,add(mul(a,rx*math.cos(k)),mul(z,rz*math.sin(k))))
            ring.append((v,norm,b(v) if callable(b) else one(b)))
        rings.append(ring)
    for i in range(len(rings)-1):
        for j in range(n):g.face((rings[i][j],rings[i+1][j],rings[i+1][(j+1)%n],rings[i][(j+1)%n]),color)
    for i in (0,-1):
        t=unit(sub(centers[i],centers[1 if i==0 else -2]))
        for j in range(n):
            a,b0=rings[i][j],rings[i][(j+1)%n]
            g.face(((centers[i],t,a[2]),(a[0],t,a[2]),(b0[0],t,b0[2])),color)
# Surface charts sample the same lofts as the suit. Flatlock seams and appliqué stay
# against the body and take its blend weights rather than floating with a single bone.
def chart(rings,t,y,lift=.0018):
    for a,b in zip(rings,rings[1:]):
        if y<=b[1]: break
    f=sat((y-a[1])/(b[1]-a[1]));cx,_,cz,rx,rz=blend(a,b,f)
    normal=unit((math.cos(t)/rx,0,math.sin(t)/rz))
    return add((cx+rx*math.cos(t),y,cz+rz*math.sin(t)),mul(normal,lift)),normal
def piped(g,rings,angles,ys,skin,color,width=.0025):
    spine=[chart(rings,t,y)[0] for t,y in zip(angles,ys)]
    along(g,spine,[width]*len(spine),skin,color,5)
def woven(g,rings,columns,skin,color):
    # A strip of four-sided facets; inputs are upper/lower (angle,height) pairs.
    rows=[]
    for colm in columns:
        row=[]
        for t,y in colm:
            pos,n=chart(rings,t,y,.0035);row.append((pos,n,skin(pos)))
        rows.append(row)
    for a,b in zip(rows,rows[1:]): g.face((a[0],a[1],b[1],b[0]),color)
def wing_mark(g,rings,trunk,side):
    # Two strokes are one Atlantic shearwater in a banking turn, not lettering.
    line=[(-1.02,1.323,1.337),(-.78,1.315,1.344),(-.48,1.291,1.322),
          (-.18,1.267,1.297),(.02,1.269,1.286),(.37,1.296,1.309),
          (.65,1.321,1.332),(.90,1.31,1.314)]
    woven(g,rings,[[(side+t,lo),(side+t,hi)] for t,lo,hi in line],trunk,'oat')
    woven(g,rings,[[(side+t,lo),(side+t,hi)] for t,lo,hi in
        [(-.68,1.280,1.284),(-.43,1.266,1.281),(-.15,1.248,1.261),
         (.03,1.246,1.251),(.25,1.26,1.263)]],trunk,'sun')
def build_rider():
    g=Geo()
    torso=[(.0,.805,.024,.056,.073),(.0,.836,.023,.122,.103),(0,.88,.019,.157,.126),(0,.923,.017,.162,.126),(0,.977,.012,.143,.111),(0,1.043,.005,.123,.093),(0,1.103,.001,.128,.097),(0,1.174,-.001,.151,.108),(0,1.224,-.008,.163,.117),(0,1.268,-.006,.169,.123),(0,1.299,-.003,.173,.121),(0,1.334,0,.181,.116),(0,1.371,.002,.197,.106),(0,1.406,.005,.196,.091),(0,1.434,.006,.160,.073),(0,1.451,.007,.103,.057),(0,1.463,.003,.052,.044)]
    # A swimmer's tapered rib cage and defined deltoids keep their shapes at ride distance.
    torso=[(x,y,z,rx*(1+.064*sat((y-1.11)/.17)-.055*sat((1.10-y)/.08)),rz*(1+.055*sat((y-1.13)/.16))) for x,y,z,rx,rz in torso]
    def suit_tone(p,n):
        x,y,z=p
        # The wetsuit reads as a single sculpt, with continuous blue-black
        # pigment and one terracotta shoulder yoke, not stacked coloured rings.
        v=sat((y-.90)/.50)
        edge=abs(n[0])
        base=mix_hex('1C3B4B','507889',.14+.38*v+.23*edge)
        hem=1.257-.063*(abs(x)/.2)**1.4+.026*(z/.13)
        yoke=sat((y-hem)/.049)
        collar=sat((y-1.428)/.034)
        return mix_hex(mix_hex(base,mix_hex('C85A3F','FFAB78',.40+.40*edge),yoke), '305362', collar)
    trunk=lambda p:seq(p[1],[(.84,'Hips'),(.963,'Hips'),(1.09,'Spine'),(1.185,'Spine'),(1.266,'Chest')])
    def dip(i,t):
        strength=max(0,1-abs(i-11)/4)
        return -.038*strength*abs(math.sin(t))**1.5 +.008*strength*math.cos(t)
    loft(g,torso,32,trunk,lambda *unused:suit_tone,lambda i,j,t,p:(p[0],p[1]+dip(i,t),p[2]))
    wing_mark(g,torso,trunk,PI/2)
    wing_mark(g,torso,trunk,-PI/2)
    # A true thin back zip, following the same spine weights and the yoke contour.
    tape=[]
    for i in range(5,16):
        cx,y,cz,rx,rz=torso[i];v=y+dip(i,PI/2);row=[]
        for x in (-.0033,.0033):row.append(((x,v,cz+rz+.0018),(0,0,1),trunk((x,v,cz+rz))))
        tape.append(row)
    for a,b in zip(tape,tape[1:]):g.face((a[0],b[0],b[1],a[1]),'rib')
    along(g,[(.003,1.435,.079),(.015,1.407,.091),(.022,1.379,.103)],[.0018,.003,.0017],'Chest','soot',7)

    loft(g,[(0,1.44,.004,.052,.047),(0,1.476,.004,.048,.045),(0,1.522,.003,.052,.049),(0,1.554,0,.063,.050)],18,
        lambda p:seq(p[1],[(1.445,'Chest'),(1.483,'Neck'),(1.52,'Neck'),(1.55,'Head')]),lambda i,j,t,y:'soot' if i==0 else 'skin')
    # Long-axis face sections place the chin, brow ridge, ears and nose rather than a sphere.
    face=[(0,1.507,-.034,.036,.035),(0,1.522,-.025,.058,.061),(0,1.538,-.019,.070,.075),(0,1.546,-.014,.077,.077),
        (0,1.560,-.011,.081,.082),(0,1.57,-.010,.084,.085),(0,1.584,-.009,.090,.088),
        (0,1.597,-.008,.093,.090),(0,1.612,-.006,.093,.092),(0,1.620,-.004,.092,.093),
        (0,1.633,-.003,.090,.093),(0,1.647,0,.089,.092),(0,1.662,.001,.089,.092),
        (0,1.689,.005,.082,.080),(0,1.715,.01,.059,.059),(0,1.727,.012,.022,.031)]
    def gaussian(x,y,at_x,at_y,wx,wy):
        return math.exp(-((x-at_x)/wx)**2-((y-at_y)/wy)**2)
    def face_relief(p,t):
        x,y,z=p; xx=abs(x); front=max(0,-math.sin(t))
        cheek=gaussian(xx,y,.055,1.589,.022,.014)
        socket=gaussian(xx,y,.041,1.611,.022,.009)
        chin=gaussian(xx,y,.008,1.535,.027,.011)
        muzzle=gaussian(xx,y,.013,1.555,.029,.012)
        brow=gaussian(xx,y,.039,1.633,.027,.008)
        # Continuous nasal planes, not a cone stuck to an ellipsoid. Extra angles
        # on the front capture both nostrils while the hidden scalp stays sparse.
        bridge=gaussian(xx,y,0,1.610,.010,.030)
        nose_tip=gaussian(xx,y,0,1.590,.015,.008)
        wing=gaussian(xx,y,.014,1.584,.007,.006)
        return (x,y,z+front*(-.005*cheek+.003*socket-.004*chin-.002*muzzle-.003*brow
            -.014*bridge-.018*nose_tip-.008*wing))
    def pigment(p,n):
        x,y,z=p;fr=max(0,-n[2]);xx=abs(x)
        flush=.35*gaussian(xx,y,.055,1.585,.034,.018)+.19*gaussian(xx,y,.012,1.55,.026,.008)
        shade=.14*gaussian(xx,y,.04,1.615,.025,.01)+.14*gaussian(xx,y,.088,1.628,.019,.036)
        return tuplecolor((189,155,137),(167,115,103),sat((flush+shade)*fr))
    def tuplecolor(c1,c2,t):return ''.join('%02x'%round(x+(y-x)*t) for x,y in zip(c1,c2))
    def facial_z(x,y):
        for a,b in zip(face,face[1:]):
            if y<=b[1]: break
        f=sat((y-a[1])/(b[1]-a[1]));cx,_,cz,rx,rz=blend(a,b,f)
        t=-math.acos(max(-1,min(1,(x-cx)/rx)))
        return face_relief((x,y,cz+rz*math.sin(t)),t)[2]
    face.extend([(0,1.578,-.0095,.088,.087),(0,1.59,-.009,.092,.089)])
    face.sort(key=lambda r:r[1])
    face_angles=sorted([(-PI/2+d)%TAU for d in [0,.054,.112,.187,.295,.46,.64,.84,1.08,1.36,
        1.64,1.96,2.25,2.56,2.86,PI,-2.86,-2.56,-2.25,-1.96,-1.64,-1.36,-1.08,-.84,-.64,-.46,-.295,-.187,-.112,-.054]])
    loft(g,face,len(face_angles),'Head',lambda *unused:pigment,lambda i,j,t,p:face_relief(p,t),samples=face_angles)
    for s,k in [('L',-1),('R',1)]:
        arm=lambda p,s=s:seq(p[1],[(.878,'Hand'+s),(.922,'ForeArm'+s),(1.095,'ForeArm'+s),(1.167,'UpperArm'+s),(1.391,'UpperArm'+s),(1.438,'Chest')])
        ar=[(.382,.858,-.023,.031,.026),(.378,.907,-.022,.032,.029),(.363,.952,-.014,.037,.036),(.344,1.028,-.006,.043,.043),(.323,1.093,.006,.046,.045),(.302,1.142,.012,.044,.043),(.282,1.196,.012,.047,.048),(.254,1.261,.008,.055,.057),(.23,1.318,.002,.058,.061),(.205,1.373,.003,.063,.065),(.188,1.411,.004,.061,.061),(.17,1.432,.005,.040,.043)]
        arms=[(k*x,y,z,rx*(1+.10*sat((y-1.16)/.18)),rz*(1+.10*sat((y-1.16)/.18))) for x,y,z,rx,rz in ar]
        def arm_tone(p,n):
            y=p[1]; outer=sat(k*n[0])
            neoprene=mix_hex('254B5D','4B7890',.18+.31*outer+sat((y-1.06))*.6)
            coral=mix_hex('C5735A','EF9372',.29+.54*outer)
            cuff=1-sat((abs(y-.915)-.009)/.014)
            shoulder=sat((y-(1.192-.094*outer))/.048)
            return mix_hex(mix_hex(neoprene,coral,shoulder),'6C9C9C',.49*cuff)
        loft(g,arms,20,arm,lambda *unused:arm_tone)
        # Hand with knuckles, coloured wet cuff, separate thumb and tapering digits.
        hand='Hand'+s
        loft(g,[(.402*k,.785,-.035,.030,.025),(.399*k,.806,-.03,.034,.029),(.391*k,.84,-.023,.036,.028),(.384*k,.873,-.024,.029,.024),(.378*k,.898,-.024,.031,.026)],12,hand,'skin')
        for q in range(4):
            dx=(-.021+.014*q)*k; end=.742+abs(q-1)*.008
            along(g,[(.40*k+dx,.808,-.042),(.404*k+dx*1.03,.775,-.046),(.407*k+dx*1.12,end,-.057)],[.009,.008,.0055],hand,'skin',7)
        along(g,[(.383*k,.844,-.032),(.365*k,.817,-.053),(.36*k,.783,-.059)],[.013,.011,.007],hand,'skin',8)
        # Web, nails and tendons are sculpted on the dorsal surface; no extra hand material.
        for q in range(4):
            dx=(-.021+.014*q)*k; end=.742+abs(q-1)*.008
            x=.407*k+dx*1.12
            g.face(tuple(((x+u,end+y,-.062),(0,0,-1),one(hand)) for u,y in
                [(-.003,.009),(.003,.009),(.002,.003),(-.002,.003)]),'D5B6A1')
        leg=lambda p,s=s:seq(p[1],[(.073,'Foot'+s),(.121,'Shin'+s),(.425,'Shin'+s),(.51,'UpperLeg'+s),(.851,'UpperLeg'+s),(.93,'Hips')])
        lo=[(.111,.073,.012,.033,.040),(.111,.117,.012,.036,.041),(.111,.167,.017,.038,.045),(.112,.233,.020,.050,.056),(.111,.309,.018,.060,.071),(.11,.366,.007,.057,.063),(.108,.423,-.003,.049,.048),(.108,.465,-.012,.051,.056),(.107,.503,-.011,.052,.058),(.108,.57,.001,.065,.076),(.106,.639,.004,.075,.088),(.103,.696,.009,.082,.097),(.1,.719,.011,.084,.100),(.096,.78,.014,.09,.108),(.092,.843,.019,.092,.111),(.087,.895,.023,.091,.100),(.083,.926,.023,.070,.078)]
        legs=[(k*x,y,z,rx,rz) for x,y,z,rx,rz in lo]
        def leg_tone(p,n):
            y=p[1]; outer=sat(k*n[0])
            base=mix_hex('203B4C','53798C',.10+.44*outer+.13*sat(y))
            knee=(1-sat(abs(y-.47)/.14))*sat(-n[2])
            ankle=1-sat((abs(y-.135)-.010)/.016)
            return mix_hex(mix_hex(base,'1C3342',.63*knee),'598487',.62*ankle)
        loft(g,legs,20,leg,lambda *unused:leg_tone)
        foot='Foot'+s
        loft(g,[(.112*k,.001,-.054,.043,.103),(.113*k,.012,-.056,.047,.115),(.112*k,.031,-.052,.049,.121),(.111*k,.048,-.034,.044,.105),(.111*k,.071,.001,.037,.065),(.111*k,.099,.009,.032,.040)],16,foot,'skin')
        # Five tapered toe tips carve out the formerly oval forefoot. The tips
        # stay above the same contact plane and preserve the original ankle mark.
        for toe in range(5):
            dx=(-.026+.014*toe)*k; size=.0125-.00115*toe
            ell(g,(.112*k+dx,.017,-.154+.007*toe),(size,.012+.002*(toe==0),.035-.002*toe),
                foot,'skin',7,3,(0,.15))
        # Ankle cuff identifies back-foot leash without darkening both silhouettes.
        if k>0:loft(g,[(.111*k,.106,.011,.0365,.043),(.111*k,.130,.014,.038,.044),(.111*k,.135,.014,.0375,.045)],16,'ShinR','soot')
        ell(g,(.089*k,1.592,.011),(.016,.029,.013),'Head','warm',12,7,(0,.12))
        # Almond lash lines, brow and raised bridge keep the face legible obliquely without cartoon eyes.
        ey=[]; up=[]
        for j in range(9):
            u=j/8;xx=.018+.044*u;yy=1.610+.002*u;zz=facial_z(xx*k,yy)-.0018
            v=(xx*k,yy,zz);normal=unit((k*xx/.093,0,-1)); arc=math.sin(PI*u)**.77
            ey.append([(add(v,(0,-.0036*arc,0)),normal,one('Head')),(add(v,(0,.0058*arc,0)),normal,one('Head'))]);up.append(ey[-1][1][0])
        for a,b in zip(ey,ey[1:]):g.face((a[0],b[0],b[1],a[1]),'sclera')
        along(g,up,[.0007,.0010,.0013,.0013,.0014,.0014,.0013,.0010,.0007],'Head','lash',7)
        along(g,[a[0][0] for a in ey],[.0004,.0007,.0007,.0007,.0008,.0006,.0006,.0006,.0003],'Head','warm',5)
        ex=.039*k;ez=facial_z(ex,1.612)-.0027
        ell(g,(ex,1.612,ez),(.0065,.0048,.0027),'Head','eye',10,5)
        for j in range(7):
            angles=[j*TAU/7,(j+1)*TAU/7]
            points=[(ex,1.612,ez-.0038)]+[(ex+.0024*math.cos(t),1.612+.0031*math.sin(t),ez-.0035) for t in angles]
            g.face(tuple((v,(0,0,-1),one('Head')) for v in points),'hair')
        along(g,[(u*k,y,facial_z(u*k,y)-.0015) for u,y in [(.020,1.631),(.033,1.635),(.045,1.636),(.057,1.634),(.065,1.630)]],[.002,.0038,.0038,.0029,.0009],'Head','strand',7)
    lips=[]
    for j in range(15):
        u=(j-7)/7; x=u*.025; arch=max(0,1-u*u)
        y=1.553+.0018*u*u+.0009*math.exp(-((abs(u)-.32)/.17)**2)
        mouth=[]
        for dy,dz in [(.0031*arch+.0013*arch*math.cos(u*PI*2),0),(.001*arch,-.0027*arch),
                      (-.0002*arch,-.0017*arch),(-.0038*arch,-.0028*arch),(-.006*arch,0)]:
            v=(x,y+dy,facial_z(x,y+dy)-.001+dz)
            mouth.append((v,unit((u*.3,.14 if dy>0 else -.12,-1)),one('Head')))
        lips.append(mouth)
    for a,b in zip(lips,lips[1:]):
        for i,c in enumerate(('A77B70','805E57','AB7C72','B28C80')):g.face((a[i],b[i],b[i+1],a[i+1]),c)
    # Hairline varies from high forehead to the nape, joined to a swept knot.
    hair=[]
    for v in [0,.08,.23,.46,.66,.82,.94,1]:
        row=[]
        for j in range(34):
            t=TAU*j/34; lo=1.617-.053*math.sin(t)+.013*math.cos(3*t+.61)-.004*math.cos(5*t-.23); y=lo+(1.744-lo)*v
            ry=(y-1.628)/.122; radius=(max(.012,1-ry*ry))**.5
            ripple=1+.013*math.cos(4*t+v*1.4)
            row.append((.100*radius*ripple*math.cos(t),y,.007+.114*radius*ripple*math.sin(t)))
        hair.append(row)
    hair.append([(.005+.010*math.cos(TAU*j/34),1.751,.014+.011*math.sin(TAU*j/34)) for j in range(34)])
    def wet_hair(p,n):
        t=math.atan2(p[2]-.007,p[0]);y=p[1]
        flow=(.5+.5*math.cos(3*t+10*(y-1.6)+.5*math.sin(t*2)))**2
        return tuplecolor((69,42,38),(121,75,53),.61*flow)
    hair_points=g.lattice(hair,lambda i,j,p:one('Head'),lambda i,j:wet_hair)
    for j in range(34):g.face((((.005,1.753,.014),(0,1,0),one('Head')),hair_points[-1][j],hair_points[-1][(j+1)%34]),'strand')
    # Fine, swept fringe follows the brow without covering the eyes.
    for k in (-1,1):
        for j in range(2):
            pts=[(k*(.019+.013*j),1.681+.008*j,-.076),(k*(.043+.013*j),1.673+.010*j,-.080),
                 (k*(.066+.006*j),1.657+.008*j,-.064),(k*(.076+.008*j),1.641+.004*j,-.050)]
            along(g,pts,[(.003,.004),(.007,.005),(.005,.004),(.001,.001)],'Head','strand',7)
    ell(g,(0,1.642,.111),(.068,.056,.051),'Head','hair',15,9,(.1,.42))
    ell(g,(.008,1.635,.135),(.048,.038,.04),'Head','strand',12,6,(.15,-.3))
    for offset in (-.026,-.008,.013,.028):
        along(g,[(offset*.78,1.688,.118),(offset,1.680,.149),(offset*.96,1.660,.166),(offset*.64,1.634,.166)],[.0035,.004,.004,.002],'Head','strand',7)
    for k in (-1,1):
        along(g,[(k*.071,1.679,-.050),(k*.085,1.648,-.044),(k*.088,1.608,-.040),(k*.085,1.574,-.016)],[.012,.012,.009,.002],'Head','strand')
    # Swept wet locks catch the rim light along the crown and temples. Their widths
    # taper into the knot and break the old smooth helmet contour at silhouette.
    for side in (-1,1):
        for j in range(2):
            line=[]
            for idx,(u,yy) in enumerate([(0,1.672),(.12,1.69),(.30,1.704),(.50,1.710),
                    (.67,1.698),(.83,1.68),(1,1.655)]):
                yy+=.004*min(j,3)*math.sin(u*PI)
                t=-.92+u*2.35+j*.115; v=(yy-1.628)/.122; radius=math.sqrt(max(.012,1-v*v))
                line.append((side*(.099*radius)*math.cos(t),yy,.007+.112*radius*math.sin(t)))
            along(g,line,[(.0016,.002),(.005,.007),(.006,.008),(.006,.007),
                (.006,.008),(.005,.007),(.002,.003)],'Head','strand' if j in (0,2) else 'hair',7)
        along(g,[(side*.086,1.64,-.036),(side*.096,1.625,-.031),
            (side*.097,1.603,-.020),(side*.088,1.57,-.011)],
            [.007,.007,.004,.0009],'Head','strand',7)
    # Lúa's twisted roped plait and waxed ties read from the chase view. Three
    # tapering locks wind around a curved axis; no alpha cards, textures or physics.
    for strand,tone in enumerate(('strand','hair','hairlight')):
        line=[];sizes=[]
        for j in range(17):
            t=j/16; phase=TAU*(strand/3+t*1.62)
            rad=.020*(1-.63*t)
            line.append((.014+.040*t+rad*math.cos(phase),1.647-.173*t,
                .141+.061*math.sin(t*PI*.72)+rad*math.sin(phase)))
            sizes.append((.020-.011*t,.018-.010*t))
        along(g,line,sizes,'Head',tone,7)
    for y,x,z,rad in [(1.638,.019,.15,.034),(1.485,.053,.193,.014)]:
        along(g,[(x,y+.004,z),(x+.002,y-.005,z+.002)],[rad,rad],'Head','clay',10)
    # Ear helix and upper lip shadow complete the profile in the tube camera.
    for k in (-1,1):
        along(g,[(k*.098,1.58,.021),(k*.104,1.599,.026),(k*.101,1.614,.014),
            (k*.097,1.61,.000)], [.0028,.0032,.004,.0024],'Head','skin',6)
        points=[(k*x,y,facial_z(k*x,y)-.0011) for x,y in [(.005,1.582),(.011,1.581),(.015,1.584)]]
        along(g,points,[.0007,.0016,.0007],'Head','warm',6)
    return g
def build_board():
    g=Geo()
    # Longitudinal stations: tail run-out, widest point ahead of centre, raised and tapered nose.
    stations=[(-1.095,.002,.154),(-1.076,.023,.144),(-1.016,.071,.116),(-.923,.124,.084),(-.81,.171,.061),(-.68,.209,.041),(-.51,.246,.024),(-.31,.267,.015),(-.12,.273,.010),(.10,.268,.009),(.34,.252,.012),(.55,.225,.019),(.7,.202,.028),(.79,.183,.034),(.87,.158,.044),(.94,.128,.057),(.968,.110,.062)]
    def height(z):
        i=next((k for k in range(len(stations)-1) if z<=stations[k+1][0]),len(stations)-2)
        za,wa,ra=stations[i];zb,wb,rb=stations[i+1]
        z0,w0,r0=stations[max(0,i-1)];z1,w1,r1=stations[min(len(stations)-1,i+2)]
        t=sat((z-za)/(zb-za)); u=1-t
        def hermite(before,a,b,after):
            da=(b-before)*(zb-za)/(zb-z0)
            db=(after-a)*(zb-za)/(z1-za)
            return max(min(a,b),min(max(a,b),u*u*(a*(1+2*t)+da*t)+t*t*(b*(3-2*t)-db*u)))
        return hermite(r0,ra,rb,r1),hermite(w0,wa,wb,w1)
    def top(z,u):
        h,_=height(z);return h+.008-.029*abs(u)**3.6
    def tip(z,u):
        return z-.044*(1-abs(u))**1.4*sat((z-.82)/.15)
    # One clear turquoise inlay; its crisp edge is actual resin topology
    # rather than interpolation between contrasting vertex colours.
    def columns(z):
        center=.26*math.sin(1.7*z-.15)
        left,right=center-.24,center+.24
        return [-1,-.94,(-.94+left)*.5,left,(left+center)*.5,center,
            (center+right)*.5,right,(right+.94)*.5,.94,1]
    def dye(j):
        if j in (0,9):return 'rail'
        return '546F75' if 3<=j<=6 else 'EDDCBC'
    # Keep original outline/rocker controls; add stations near highly curved
    # nose and tail, where a bigger screen silhouette exposes polygon corners.
    zs=[z for z,_,_ in stations]
    zs+= [(za+zb)*.5 for (za,_,_),(zb,_,_) in zip(stations,stations[1:]) if za<-.68 or za>.54]
    zs.sort()
    topgrid=[];botgrid=[]
    for z in zs:
        h,w=height(z)
        us=columns(z)
        topgrid.append([(w*u,top(z,u),tip(z,u)) for u in us])
        botgrid.append([(w*u,h-.060+.017*u*u,tip(z,u)) for u in reversed(us)])
    g.lattice(topgrid,lambda *a:[],lambda i,j:dye(j),False)
    g.lattice(botgrid,lambda *a:[],lambda i,j:dye(9-j),False)
    for k in (-1,1):
        rail=[]
        for i,z in enumerate(zs):
            h,w=height(z)
            zp,zn=zs[max(0,i-1)],zs[min(len(zs)-1,i+1)]
            dw=(height(zn)[1]-height(zp)[1])/(zn-zp)
            row=[]
            for theta in [PI*.5,PI*.21,-PI*.21,-PI*.5]:
                x=k*(w+.006*math.cos(theta)*sat(w/.08))
                y=h-.032+.011*math.sin(theta)
                normal=unit((k*math.cos(theta),math.sin(theta),-dw*math.cos(theta)))
                row.append(((x,y,z),normal,[]))
            rail.append(row)
        for a,b in zip(rail,rail[1:]):
            for j in range(len(a)-1):g.face((a[j],b[j],b[j+1],a[j+1]),'rail')
    for i,dirz in [(0,-1),(-1,1)]:
        for j in range(len(us)-1):
            k0=len(us)-1-j; nr=(0,0,dirz)
            g.face(tuple((p,nr,[]) for p in (topgrid[i][j],topgrid[i][j+1],botgrid[i][k0-1],botgrid[i][k0])),'sun')
    # One continuous EVA pad, with a soft heel-to-toe bevel and no tiny stripes.
    def patch(xz,color,yoff=.004):
        pts=[]
        for x,z in xz:
            _,w=height(z)
            pts.append(((x,top(z,x/w)+yoff,z),(0,1,0),[]))
        for i in range(1,len(pts)-1):g.face((pts[0],pts[i],pts[i+1]),color)
    for k in (-1,1):
        pad=[(.014,.30),(.080,.303),(.123,.320),(.155,.374),(.16,.51),(.155,.61),
             (.145,.72),(.117,.819),(.087,.853),(.030,.85),(.014,.827)]
        patch([(k*x,z) for x,z in pad],'pad',.006)
    # A larger unlettered insignia reads at chase distance without aliasing.
    x0,z0=.008,-.46;r=.049
    patch([(x0+r*math.cos(t*TAU/20),z0+r*math.sin(t*TAU/20)) for t in range(20)],'clay',.005)
    # Three swept fins moulded into the underside; 7 station foil with cant and rearward rake.
    def fin(x,z,sign,depth):
        outline=[(z-.106,0),(z-.054,-.031),(z+.026,-depth*.88),(z+.082,-depth),(z+.089,-depth*.87),(z+.061,-.045),(z+.079,-.002)]
        h,w=height(z);y=h-.048;side=[]
        for s in (-1,1):
            poly=[((x +s*.006 +sign*(-yy)*.21,y+yy,zz),(s,0,0),[]) for zz,yy in outline]
            for i in range(1,len(poly)-1):g.face((poly[0],poly[i],poly[i+1]),'fin' if sign!=0 else 'ink')
            side.append(poly)
        for i in range(len(outline)):
            k=(i+1)%len(outline)
            p0,p1,p2,p3=side[0][i][0],side[0][k][0],side[1][k][0],side[1][i][0];n=unit(cross(sub(p1,p0),sub(p2,p0)))
            g.face(tuple((p,n,[]) for p in (p0,p1,p2,p3)),'rail')
    fin(0,.71,0,.137);fin(-.129,.56,-1,.106);fin(.129,.56,1,.106)
    return g
def save(g,path,skinned):
    data=bytearray();views=[];access=[]
    def acc(vals,fmt,typ,component,mm=False,target=None):
        while len(data)%4:data.extend(b'\0')
        o=len(data)
        for v in vals:data.extend(struct.pack('<'+fmt,*v))
        bv=dict(buffer=0,byteOffset=o,byteLength=len(data)-o)
        if target:bv['target']=target
        a=dict(bufferView=len(views),componentType=component,count=len(vals),type=typ)
        if fmt=='4B' and typ=='VEC4' and component==5121 and target==34962 and vals is g.c:a['normalized']=True
        if mm:a.update(min=list(map(min,zip(*vals))),max=list(map(max,zip(*vals))))
        views.append(bv);access.append(a);return len(access)-1
    attrs=dict(POSITION=acc(g.pos,'3f','VEC3',5126,True,34962),NORMAL=acc(g.n,'3f','VEC3',5126,target=34962),COLOR_0=acc(g.c,'4B','VEC4',5121,target=34962))
    if skinned:
        attrs['JOINTS_0']=acc(g.j,'4B','VEC4',5121,target=34962)
        # glTF UNORM8 weights, correcting the dominant weight so each quartet sums
        # exactly to one. Max error per influence is half a quantisation step.
        packed=[]
        for w in g.w:
            q=[round(v*255) for v in w];q[max(range(4),key=w.__getitem__)]+=255-sum(q);packed.append(q)
        attrs['WEIGHTS_0']=acc(packed,'4B','VEC4',5121,target=34962)
        access[attrs['WEIGHTS_0']]['normalized']=True
    idx=acc([(i,) for i in g.ix],'H','SCALAR',5123,target=34963)
    primitive=dict(attributes=attrs,indices=idx,material=0)
    d=dict(asset=dict(version='2.0',generator='Gherkin Games / hand-lofted Salitre'),scene=0,scenes=[{'nodes':[0]}],
        meshes=[dict(primitives=[primitive])],materials=[dict(name='Saltwashed pigments',pbrMetallicRoughness=dict(baseColorFactor=[1,1,1,1],metallicFactor=0,roughnessFactor=.78 if skinned else .47))])
    if skinned:
        nodes=[dict(name="Lua",children=[1,2]),dict(name='LuaSkin',mesh=0,skin=0)]
        for n in ORDER:
            p=P[n];c=[i+2 for i,child in enumerate(ORDER) if P[child]==n];b=dict(name=n,translation=list(sub(J[n],J[p])) if p else list(J[n]))
            if c:b['children']=c
            nodes.append(b)
        mat=[]
        for n in ORDER:
            x,y,z=J[n];mat.append((1,0,0,0, 0,1,0,0, 0,0,1,0, -x,-y,-z,1))
        d['skins']=[dict(name='LuaRig',inverseBindMatrices=acc(mat,'16f','MAT4',5126),joints=list(range(2,2+len(ORDER))),skeleton=2)]
    else:nodes=[dict(name="Salitre",mesh=0)]
    d.update(nodes=nodes,bufferViews=views,accessors=access,buffers=[dict(byteLength=len(data))])
    j=json.dumps(d,separators=(',',':'),ensure_ascii=True).encode()
    j+=b' '*((-len(j))%4);data.extend(b'\0'*((-len(data))%4))
    glb=struct.pack('<4sII',b'glTF',2,28+len(j)+len(data))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(data),b'BIN\0')+data
    path.write_bytes(glb)
    print(path.name,len(g.pos),'vertices',len(g.ix)//3,'triangles',len(glb),'bytes')
if __name__=='__main__':
    save(build_rider(),ROOT/'lua.glb',True); save(build_board(),ROOT/'salitre.glb',False)
