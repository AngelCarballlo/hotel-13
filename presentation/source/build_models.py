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
def col(name):
    h=PALETTE.get(name,name)
    a=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(round((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4)*255) for x in a)+(255,)
PALETTE=dict(skin='C88962',warm='B67457',lip='925E50',hair='4A3830',strand='604437',lash='48372F',eye='493F30',sclera='BDA78C',
     soot='24373B',kelp='304B4C',rib='3C5A59',sleeve='BA5D40',clay='D06C48',sun='E59E57',gold='F1BD73',
     ink='233F48',rail='B85C43',cream='E8D9B3',foam='F7E7C3',honey='EDB167',string='A3794E',pad='344744',
     padedge='53615A',fin='9A5139')
J={}; P={}; ORDER=[]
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
        ids=[self.point(*v,c) for v in points]; self.ix.extend(ids[:3])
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
def loft(g,rings,n,skin,color,distort=None,phase=0):
    pos=[]
    for i,(cx,y,cz,rx,rz) in enumerate(rings):
        row=[]
        for j in range(n):
            t=phase+TAU*j/n; p=(cx+rx*math.cos(t),y,cz+rz*math.sin(t))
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
            ring.append((v,norm,one(b)))
        rings.append(ring)
    for i in range(len(rings)-1):
        for j in range(n):g.face((rings[i][j],rings[i+1][j],rings[i+1][(j+1)%n],rings[i][(j+1)%n]),color)
    for i in (0,-1):
        t=unit(sub(centers[i],centers[1 if i==0 else -2]))
        for j in range(n):
            a,b0=rings[i][j],rings[i][(j+1)%n]
            g.face(((centers[i],t,a[2]),(a[0],t,a[2]),(b0[0],t,b0[2])),color)
def build_rider():
    g=Geo()
    torso=[(.0,.805,.024,.056,.073),(.0,.836,.023,.122,.103),(0,.88,.019,.157,.126),(0,.923,.017,.162,.126),(0,.977,.012,.143,.111),(0,1.043,.005,.123,.093),(0,1.103,.001,.128,.097),(0,1.174,-.001,.151,.108),(0,1.224,-.008,.163,.117),(0,1.268,-.006,.169,.123),(0,1.299,-.003,.173,.121),(0,1.334,0,.181,.116),(0,1.371,.002,.197,.106),(0,1.406,.005,.196,.091),(0,1.434,.006,.160,.073),(0,1.451,.007,.103,.057),(0,1.463,.003,.052,.044)]
    def suit(i,j,t,y):
        x,z=math.cos(t),math.sin(t)
        if i>=15:return 'soot'
        if i>=11:return 'sun'
        if i==10:return 'clay'
        if abs(x)>.78 and y<1.25:return 'kelp'
        return 'soot' if z>-.5 else 'kelp'
    trunk=lambda p:seq(p[1],[(.84,'Hips'),(.963,'Hips'),(1.09,'Spine'),(1.185,'Spine'),(1.266,'Chest')])
    def dip(i,t):
        strength=max(0,1-abs(i-11)/4)
        return -.038*strength*abs(math.sin(t))**1.5 +.008*strength*math.cos(t)
    loft(g,torso,32,trunk,suit,lambda i,j,t,p:(p[0],p[1]+dip(i,t),p[2]))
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
    loft(g,[(0,1.507,-.034,.036,.035),(0,1.522,-.025,.058,.061),(0,1.546,-.014,.077,.077),(0,1.57,-.010,.084,.085),
        (0,1.602,-.007,.093,.090),(0,1.633,-.003,.090,.093),(0,1.662,.001,.089,.092),(0,1.689,.005,.082,.080),
        (0,1.715,.01,.059,.059),(0,1.727,.012,.022,.031)],24,'Head','skin')
    for s,k in [('L',-1),('R',1)]:
        arm=lambda p,s=s:seq(p[1],[(.878,'Hand'+s),(.922,'ForeArm'+s),(1.095,'ForeArm'+s),(1.167,'UpperArm'+s),(1.391,'UpperArm'+s),(1.438,'Chest')])
        ar=[(.382,.858,-.023,.031,.026),(.378,.907,-.022,.032,.029),(.363,.952,-.014,.037,.036),(.344,1.028,-.006,.043,.043),(.323,1.093,.006,.046,.045),(.302,1.142,.012,.044,.043),(.282,1.196,.012,.047,.048),(.254,1.261,.008,.055,.057),(.23,1.318,.002,.058,.061),(.205,1.373,.003,.063,.065),(.188,1.411,.004,.061,.061),(.17,1.432,.005,.040,.043)]
        loft(g,[(k*x,y,z,rx,rz) for x,y,z,rx,rz in ar],16,arm,lambda i,j,t,y:'soot' if y<.946 else ('sun' if y>1.32 else ('clay' if y>1.092 and k==-1 else 'kelp')))
        # Hand with knuckles, coloured wet cuff, separate thumb and tapering digits.
        hand='Hand'+s
        loft(g,[(.402*k,.785,-.035,.030,.025),(.399*k,.806,-.03,.034,.029),(.391*k,.84,-.023,.036,.028),(.384*k,.873,-.024,.029,.024),(.378*k,.898,-.024,.031,.026)],12,hand,'skin')
        for q in range(4):
            dx=(-.021+.014*q)*k; end=.742+abs(q-1)*.008
            along(g,[(.40*k+dx,.808,-.042),(.404*k+dx*1.03,.775,-.046),(.407*k+dx*1.12,end,-.057)],[.009,.008,.0055],hand,'skin',7)
        along(g,[(.383*k,.844,-.032),(.365*k,.817,-.053),(.36*k,.783,-.059)],[.013,.011,.007],hand,'skin',8)
        leg=lambda p,s=s:seq(p[1],[(.073,'Foot'+s),(.121,'Shin'+s),(.425,'Shin'+s),(.51,'UpperLeg'+s),(.851,'UpperLeg'+s),(.93,'Hips')])
        lo=[(.111,.073,.012,.033,.040),(.111,.117,.012,.036,.041),(.111,.167,.017,.038,.045),(.112,.233,.020,.050,.056),(.111,.309,.018,.060,.071),(.11,.366,.007,.057,.063),(.108,.423,-.003,.049,.048),(.108,.465,-.012,.051,.056),(.107,.503,-.011,.052,.058),(.108,.57,.001,.065,.076),(.106,.639,.004,.075,.088),(.103,.696,.009,.082,.097),(.1,.719,.011,.084,.100),(.096,.78,.014,.09,.108),(.092,.843,.019,.092,.111),(.087,.895,.023,.091,.100),(.083,.926,.023,.070,.078)]
        loft(g,[(k*x,y,z,rx,rz) for x,y,z,rx,rz in lo],18,leg,lambda i,j,t,y:'skin' if y<.691 else ('rib' if y<.715 else ('soot' if k*math.cos(t)<.45 else 'kelp')))
        foot='Foot'+s
        loft(g,[(.112*k,.001,-.054,.043,.103),(.113*k,.012,-.056,.047,.115),(.112*k,.031,-.052,.049,.121),(.111*k,.048,-.034,.044,.105),(.111*k,.071,.001,.037,.065),(.111*k,.099,.009,.032,.040)],16,foot,'skin')
        # Ankle cuff identifies back-foot leash without darkening both silhouettes.
        if k>0:loft(g,[(.111*k,.106,.011,.0365,.043),(.111*k,.130,.014,.038,.044),(.111*k,.135,.014,.0375,.045)],16,'ShinR','soot')
        ell(g,(.089*k,1.592,.011),(.016,.029,.013),'Head','warm',12,7,(0,.12))
        # Almond lash lines, brow and raised bridge keep the face legible obliquely without cartoon eyes.
        ey=[]; up=[]
        for j in range(9):
            u=j/8;xx=.021+.040*u;yy=1.61+.002*u;zz=-.008-.094*math.sqrt(1-(xx/.093)**2)
            v=(xx*k,yy,zz-.0024);normal=unit((k*xx/.093,0,-1))
            ey.append([(add(v,(0,-.0028*math.sin(PI*u),0)),normal,one('Head')),(add(v,(0,.0048*math.sin(PI*u),0)),normal,one('Head'))])
            up.append(ey[-1][1][0])
        for a,b in zip(ey,ey[1:]):g.face((a[0],b[0],b[1],a[1]),'sclera')
        along(g,up,[.0007,.0010,.0013,.0013,.0013,.0013,.0013,.0010,.0007],'Head','lash',7)
        ell(g,(.039*k,1.612,-.095),(.0050,.0036,.0032),'Head','eye',9,5)
        along(g,[(.022*k,1.633,-.092),(.043*k,1.637,-.083),(.064*k,1.63,-.066)],[.0023,.0042,.0023],'Head','strand',7)
    loft(g,[(0,1.58,-.095,.019,.010),(0,1.586,-.107,.018,.014),(0,1.598,-.103,.012,.014),(0,1.617,-.092,.009,.010),(0,1.629,-.086,.008,.007)],14,'Head','skin')
    along(g,[(-.021,1.552,-.089),(-.009,1.553,-.094),(0,1.553,-.094),(.011,1.553,-.094),(.023,1.553,-.087)],[.0014,.002,.0021,.002,.0012],'Head','lip',7)
    # Hairline varies from high forehead to the nape, joined to a swept knot.
    hair=[]
    for v in [0,.08,.23,.46,.66,.82,.94,1]:
        row=[]
        for j in range(34):
            t=TAU*j/34; lo=1.621-.054*math.sin(t)+.008*math.cos(3*t+.4); y=lo+(1.744-lo)*v
            ry=(y-1.628)/.122; radius=(max(.012,1-ry*ry))**.5
            ripple=1+.016*math.cos(11*t+v*1.8)
            row.append((.100*radius*ripple*math.cos(t),y,.007+.114*radius*ripple*math.sin(t)))
        hair.append(row)
    g.lattice(hair,lambda i,j,p:one('Head'),lambda i,j:'strand' if j in (3,7,11,15,20,25,30) and 1<i<6 else 'hair')
    ell(g,(0,1.642,.111),(.068,.056,.051),'Head','hair',15,9,(.1,.42))
    ell(g,(.008,1.635,.135),(.048,.038,.04),'Head','strand',12,6,(.15,-.3))
    for offset in (-.026,-.008,.013,.028):
        along(g,[(offset*.78,1.688,.118),(offset,1.680,.149),(offset*.96,1.660,.166),(offset*.64,1.634,.166)],[.0035,.004,.004,.002],'Head','strand',7)
    for k in (-1,1):
        along(g,[(k*.071,1.679,-.050),(k*.085,1.648,-.044),(k*.088,1.608,-.040),(k*.085,1.574,-.016)],[.012,.012,.009,.002],'Head','strand')
    return g
def build_board():
    g=Geo()
    # Longitudinal stations: tail run-out, widest point ahead of centre, raised and tapered nose.
    stations=[(-1.095,.002,.154),(-1.076,.023,.144),(-1.016,.071,.116),(-.923,.124,.084),(-.81,.171,.061),(-.68,.209,.041),(-.51,.246,.024),(-.31,.267,.015),(-.12,.273,.010),(.10,.268,.009),(.34,.252,.012),(.55,.225,.019),(.7,.202,.028),(.79,.183,.034),(.87,.158,.044),(.94,.128,.057),(.968,.110,.062)]
    us=[-1,-.974,-.938,-.90,-.82,-.63,-.43,-.25,-.012,.012,.25,.43,.63,.82,.9,.938,.974,1]
    def height(z):
        for (z0,w0,r0),(z1,w1,r1) in zip(stations,stations[1:]):
            if z<=z1:
                f=sat((z-z0)/(z1-z0));return r0*(1-f)+r1*f,w0*(1-f)+w1*f
        return stations[-1][2],stations[-1][1]
    def top(z,u):
        h,w=height(z);return h+.008-.029*abs(u)**3.6
    topgrid=[];botgrid=[]
    for z,w,h in stations:
        def tip(u):return z-.044*(1-abs(u))**1.4*sat((z-.82)/.15)
        topgrid.append([(w*u,top(z,u),tip(u)) for u in us])
        botgrid.append([(w*u,h-.060+.017*abs(u)**2,tip(u)) for u in reversed(us)])
    def deck(i,j):
        u=(us[j]+us[j+1])*.5;z=(stations[i][0]+stations[i+1][0])*.5
        if abs(u)>.97:return 'rail'
        if abs(u)>.937:return 'sun'
        if abs(u)>.90:return 'honey'
        if abs(u)<.013:return 'string'
        return 'foam'
    g.lattice(topgrid,lambda *a:[],deck,False);g.lattice(botgrid,lambda *a:[],lambda i,j:'rail' if i in (0,1,2) else ('cream' if abs(us[j])>.7 else 'foam'),False)
    for k in (-1,1):
        for i in range(len(stations)-1):
            z,w,h=stations[i];zz,ww,hh=stations[i+1]
            r=[(k*w,top(z,1),z),(k*ww,top(zz,1),zz),(k*ww,hh-.043,zz),(k*w,h-.043,z)]
            g.face(tuple((p,(k,0,0),[]) for p in r),'rail')
    for i,dirz in [(0,-1),(-1,1)]:
        for j in range(len(us)-1):
            k0=len(us)-1-j; nr=(0,0,dirz)
            g.face(tuple((p,nr,[]) for p in (topgrid[i][j],topgrid[i][j+1],botgrid[i][k0-1],botgrid[i][k0])),'sun')
    # Matte EVA deck pad split around the stringer, with diagonal pressed grip channels.
    def patch(xz,color,yoff=.002):
        pts=[]
        for x,z in xz:
            _,w=height(z);pts.append(((x,top(z,x/w)+yoff,z),(0,1,0),[]))
        for i in range(1,len(pts)-1):g.face((pts[0],pts[i],pts[i+1]),color)
    def line(x1,z1,x2,z2,width,color,yoff):
        dx=x2-x1;dz=z2-z1;l=max((dx*dx+dz*dz)**.5,.0001);d=(dz/l*width*.5,-dx/l*width*.5)
        patch([(x1+d[0],z1+d[1]),(x2+d[0],z2+d[1]),(x2-d[0],z2-d[1]),(x1-d[0],z1-d[1])],color,yoff)
    for k in (-1,1):
        for z0,z1,a,b in [(.29,.36,.134,.159),(.36,.58,.159,.160),(.58,.79,.160,.140),(.79,.855,.140,.115)]:
            for j in range(5):
                u0=j/5;u1=(j+1)/5
                patch([(k*(.009+(a-.009)*u0),z0),(k*(.009+(a-.009)*u1),z0),(k*(.009+(b-.009)*u1),z1),(k*(.009+(b-.009)*u0),z1)],'pad',.006)
        for i in range(12):
            z=.34+i*.042
            line(k*.024,z+.013,k*(.110 if z>.73 else .132),z-.019,.004,'padedge',.011)
        # Resin sunrise: three original broken contour lines around a warm disc.
        line(k*.018,-.53,k*.065,-.584,.009,'ink',.002);line(k*.065,-.584,k*.081,-.58,.008,'ink',.002)
        line(k*.021,-.557,k*.060,-.605,.005,'rail',.002)
    patch([(0,-.644),(.022,-.631),(.03,-.611),(.016,-.60),(-.025,-.635)],'honey',.0025)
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
        attrs['JOINTS_0']=acc(g.j,'4B','VEC4',5121,target=34962);attrs['WEIGHTS_0']=acc(g.w,'4f','VEC4',5126,target=34962)
    idx=acc([(i,) for i in g.ix],'H','SCALAR',5123,target=34963)
    primitive=dict(attributes=attrs,indices=idx,material=0)
    d=dict(asset=dict(version='2.0',generator='Gherkin Games / hand-lofted Salitre'),scene=0,scenes=[{'nodes':[0]}],
        meshes=[dict(primitives=[primitive])],materials=[dict(name='Saltwashed pigments',pbrMetallicRoughness=dict(baseColorFactor=[1,1,1,1],metallicFactor=0,roughnessFactor=.80 if skinned else .53))])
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
