"""Raasta Raja - original passenger auto-rickshaw.  Run: /home/claude/venvs/blender/bin/python art/auto/build.py
Blender space: +Y front, +X right, Z up, origin on the ground at the wheelbase centre."""
import sys, os
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
from kit import *
import json, time
T0=time.time(); ROOT=os.path.dirname(os.path.dirname(HERE)); pi=math.pi
# ---------------------------------------------------------------- colours (linear, multiply the material)
YEL=lin(246,186,22); YELD=lin(206,146,14); LINING=lin(120,112,96); BLK=lin(30,30,32); DGREY=lin(52,53,56); GREY=lin(112,113,114)
MAROON=lin(98,34,30); PIPE=lin(214,196,160); AMBER=lin(255,132,8); RED=lin(200,14,10); STEEL=(.62,.62,.61); DARKM=(.20,.20,.20); CHROME=(.86,.86,.85); BRASS=lin(214,170,84)
BAND=lin(238,232,214); RUB=lin(38,37,37); MAT=lin(58,55,52)
def pchip(xs,ys):
    xs=np.array(xs,float); ys=np.array(ys,float)
    if xs[0]>xs[-1]: xs,ys=xs[::-1],ys[::-1]
    h=np.diff(xs); d=np.diff(ys)/h; m=np.zeros(len(xs)); m[0],m[-1]=d[0],d[-1]
    for i in range(1,len(xs)-1): m[i]=0 if d[i-1]*d[i]<=0 else 3*(h[i]+h[i-1])/((2*h[i]+h[i-1])/d[i-1]+(h[i]+2*h[i-1])/d[i])
    def f(x):
        x=min(max(x,xs[0]),xs[-1]); i=min(max(int(np.searchsorted(xs,x))-1,0),len(h)-1); t=(x-xs[i])/h[i]
        return ys[i]*(2*t**3-3*t*t+1)+h[i]*m[i]*(t**3-2*t*t+t)+ys[i+1]*(-2*t**3+3*t*t)+h[i]*m[i+1]*(t**3-t*t)
    return f
# ================================================================ BODY FORMS
cW=pchip([.33,.55,.80,.98,1.6],[.545,.560,.552,.532,.505]); cYe=pchip([.33,.80,.98,1.6],[.56,.62,.67,.56])
cYn=pchip([.33,.55,.75,.90,.98,1.1,1.3,1.6],[1.10,1.165,1.185,1.130,1.062,1.023,.962,.870]); cN=pchip([.33,.75,.98,1.6],[2.6,2.8,3.8,4.0])
LAMP=(0,1.195,.795)
def cowl(phi,z,off=0.):
    s=math.sin(math.radians(phi)); c=math.cos(math.radians(phi)); n=cN(z); r=(abs(s)**n+abs(c)**n)**(-1/n)
    x=cW(z)*r*s; y=cYe(z)+(cYn(z)-cYe(z))*r*abs(c)
    if z<.99: y+=.030*math.exp(-(x/.17)**2-((z-LAMP[2])/.13)**2)
    p=V3(x,y,z)
    if off:
        e=.4; a=cowl(phi+e if phi<89 else phi,z)-cowl(phi-e,z); b=cowl(phi,z+.004)-cowl(phi,z-.004); q=np.cross(a,b); q/=np.linalg.norm(q)
        if q[1]<0 and abs(phi)<80: q=-q
        if q[0]*phi<0 and abs(phi)>=80: q=-q
        p=p+q*off
    return p
PH=[0,5,11,17,22,26,30,33.5,36.5,39,44,50,58,68,79,90]; PH=[-p for p in PH[:0:-1]]+PH; PP=50
def cbot(phi): x=abs(cowl(phi,.45)[0]); return .33+.25*(max(0,1-(x/.392)**3.0))**.55
def ctop(phi): return .98-(max(0,abs(phi)-PP)/40)**1.4*.17
VV=[0,.06,.20,.36,.52,.67,.80,.91,1]
G=[[cowl(p,lerp(cbot(p),ctop(p),v)) for v in VV] for p in PH]
DU=lin(120,112,100)
add('Body','Paint',*grid(G),solid=.012,out=(0,.4,.6),sharp=50)
# beading on the cowl edges (door edge, wheel arch, top wings)
edge=[cowl(-p,ctop(p)) for p in PH if p>=PP]+[] # right->left handled below
for s in (-1,1):
    e=[cowl(s*p,ctop(p)) for p in PH if p>=PP]+[cowl(s*90,z) for z in np.linspace(.74,.36,4)]
    add('Body','Rubber',*tube(np.array(e)+V3(0,-.004,.002),.011,5),col=RUB)
add('Body','Rubber',*tube([cowl(p,cbot(p),-.004) for p in PH],.010,5),col=RUB)
# headlamp nacelle ring, chrome bezel, reflector bowl, lens
lx=V3(0,1,-.06); L0=V3(*LAMP)
add('Body','Paint',*lathe([(-.05,.112),(0,.112),(.016,.108),(.022,.100),(.018,.094),(-.05,.094)],24,L0,lx),sharp=45)
add('Body','Metal',*lathe([(.0,.096),(.024,.096),(.032,.092),(.033,.086),(.026,.083),(.0,.083)],24,L0,lx,closed_prof=True),col=CHROME)
add('Body','Trim',*lathe([(-.052,.113),(-.050,.118),(-.085,.080),(-.095,.040),(-.097,.0002)],16,L0,lx),col=BLK,uv='mt')
LP=[(.0,.0845),(.022,.0845),(.030,.070),(.036,.045),(.039,.020),(.0395,.0002)]; V,F=lathe(LP,24,L0,lx); ru=np.cross(V3(0,0,1),lx); ru/=np.linalg.norm(ru); rw=np.cross(lx,ru)
add('Body','LightFront',V,F,uvf=[[(.5+(V[k]-L0)@ru/.172,.5+(V[k]-L0)@rw/.172) for k in f] for f in F],ao=False,sharp=60,out=tuple(L0))
# swage band: runs from the lamp ring around the cowl, continues along the quarter panel
for s in (-1,1):
    P=[cowl(s*p,z,.003) for p,z in zip([13,17,22,28,34,40,46,52,60,70,80,89],[.735,.715,.700,.688,.680,.675,.671,.669,.667,.666,.665,.665])]
    add('Body','Trim',*sweep(P,rrect(.008,.030,.0035,1)),col=YEL,uv='semi',sharp=60)
# fresh-air slots under the screen
for s in (-1,1):
    for k in range(3):
        P=[cowl(s*p,.935-.020*k,.001) for p in (9+k,17,25-k*1.5)]; add('Body','Trim',*sweep(P,rrect(.007,.0085,0,0)),col=(.004,.004,.004),uv='mt')
        P=[cowl(s*p,.9405-.020*k,.003) for p in (9+k,17,25-k*1.5)]; add('Body','Paint',*sweep(P,rrect(.012,.004,0,0)))
# front plate
decal('Body','Trim',V3(0,cowl(0,.655)[1]+.012,.652),(-1,0,0),(0,.08,1),.34,.080,rect(0,0,512,120),t=.004)
add('Body','Metal',*box((0,cowl(0,.655)[1]+.002,.652),(.30,.016,.05),.003,1),col=DARKM)
# front indicators
for s in (-1,1):
    p=cowl(s*47,.80,.0); q=cowl(s*47,.80,.03)-p; q/=np.linalg.norm(q)
    add('Body','Trim',*lathe([(-.02,.036),(.010,.036),(.014,.032)],12,p,q,cap=True),col=BLK,uv='semi')
    add('Body','Trim',*lathe([(.012,.031),(.026,.029),(.033,.021),(.036,.0002)],12,p,q),col=AMBER,uv='gloss',ao=False,sharp=60)
# corner guards
for s in (-1,1):
    P=crom([cowl(s*38,.44,-.005),cowl(s*41,.445,.035),cowl(s*48,.45,.045),cowl(s*60,.45,.045),cowl(s*72,.447,.042),cowl(s*77,.44,-.005)],2)
    add('Body','Metal',*tube(P,.012,6),col=CHROME)
# ---------------------------------------------------------------- wheel tub, floor, sills
IA=[p for p in PH if abs(cowl(p,.45)[0])<.405]; front=[cowl(p,cbot(p),-.006) for p in IA]
front=[V3(front[0][0]-.010,front[0][1]-.012,.326)]+front+[V3(front[-1][0]+.010,front[-1][1]-.012,.326)]
tub=[[V3(q[0],y if y else q[1],q[2]) for q in front] for y in (None,.95,.80,.655)]
back=[V3(q[0],.655,.33) for q in front]
add('Body','Paint',*grid(tub+[back]),solid=.008,out=(0,.86,.25),inner=None,sharp=50,col=(.55,.55,.55))
def fhw(y): return cW(.33)*(max(0,1-(max(0,y-.56)/.54)**2.6))**(1/2.6) if y>.56 else bw(y)
bw=pchip([.56,.3,0,-.4,-.8,-1.262],[.545,.572,.602,.634,.643,.640]); crown=pchip([.33,.45,.62,.80,.90],[-.005,.012,.018,.004,-.010])
def slab(rows,z1,z0,mat,**k):
    n=len(rows[0]); T=[[V3(x,y,z1) for x,y in r] for r in rows]; B=[[V3(x,y,z0) for x,y in r] for r in rows]
    a=grid(T); b=grid(B); ring=[(i,0) for i in range(len(rows))]+[(len(rows)-1,j) for j in range(1,n)]+[(i,n-1) for i in range(len(rows)-2,-1,-1)]+[(0,j) for j in range(n-2,0,-1)]
    V,F=merge(a,b); o=len(a[0]); m=len(ring)
    F+=[(ring[q][0]*n+ring[q][1],ring[(q+1)%m][0]*n+ring[(q+1)%m][1],o+ring[(q+1)%m][0]*n+ring[(q+1)%m][1],o+ring[q][0]*n+ring[q][1]) for q in range(m)]
    return add('Body',mat,V,F,**k)
ys=[-.75,-.55,-.35,-.15,.05,.25,.45,.62,.66]; slab([[(x*(fhw(y)-(.004 if y>.5 else .02)),y) for x in np.linspace(-1,1,9)] for y in ys],.330,.300,'Paint',col=(.7,.7,.7))
XF=min(abs(front[0][0]),abs(front[-1][0]))-.012; print('tub foot x',XF+.01,[round(q[2],3) for q in front][:3])
for s in (-1,1): slab([[(s*lerp(XF,max(XF+.004,fhw(y)-.004),t),y) for t in (0,.33,.67,1)] for y in (.655,.74,.82,.90,.96,.985)],.330,.319,'Paint',col=(.7,.7,.7))
# rubber mats with ribs
def mat_(x0,x1,y0,y1,n):
    add('Body','Rubber',*box(((x0+x1)/2,(y0+y1)/2,.333),(x1-x0,y1-y0,.010),.004,1),col=MAT)
    for i in range(n):
        x=lerp(x0+.03,x1-.03,i/(n-1)); V=[(x-.007,y0+.02,.337),(x+.007,y0+.02,.337),(x+.007,y1-.02,.337),(x-.007,y1-.02,.337),(x-.003,y0+.024,.342),(x+.003,y0+.024,.342),(x+.003,y1-.024,.342),(x-.003,y1-.024,.342)]
        add('Body','Rubber',V,[(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(3,2,1,0)],col=MAT)
mat_(-.50,.50,.375,.63,10); mat_(-.52,.52,-.47,-.115,10)
for s in (-1,1):
    P=[V3(s*(bw(y)-.026),y,.332) for y in (.60,.45,.3,.15,0,-.15,-.3,-.45,-.6,-.745)]
    P[0][0]=s*(cW(.33)-.030); P[0][2]=.368; P[1][2]=.334
    add('Body','Paint',*sweep(P,rrect(.050,.075,.014,1)),sharp=50)
    P=[V3(s*(bw(y)-.026),y,.371) for y in (.52,.3,.1,-.1,-.3,-.40)]; add('Body','Metal',*sweep(P,rrect(.034,.006,.0025,1)),col=(.42,.42,.41))
# ---------------------------------------------------------------- quarter panels + rear skin (one welded surface, then solidified)
def shift(z): return .06*(max(0,z-.5)/.4)**1.3
YC=-1.262; RC=.10; AC=(-1.0,.25); AR=.258
def side(y,z,s=1):
    r=math.hypot(y-AC[0],z-AC[1]); fl=.014*math.exp(-((r-AR)/.028)**2)
    return V3(s*(bw(y)+crown(z)+fl),y+shift(z)*sstep(.9,1.262,-y),z)
RZ=[.90,.86,.80,.72,.64,.56,.48,.40,.33]
fe=[(-.365,.33),(-.385,.45),(-.43,.60),(-.495,.74),(-.555,.83),(-.62,.885),(-.70,.90)]
out_=fe+[(lerp(-.70,YC,t),.90) for t in np.linspace(0,1,8)[1:]]+[(YC,z) for z in RZ[1:]]
N_=len(out_); a0=math.asin((.33-AC[1])/AR); arch=[(AC[0]+AR*math.cos(a),AC[1]+AR*math.sin(a)) for a in np.linspace(a0,pi-a0,N_)]
parts=[]
for s in (-1,1): parts.append(grid([[side(lerp(a[0],o[0],t),lerp(a[1],o[1],t),s) for a,o in zip(arch,out_)] for t in (0,.06,.18,.40,.70,1)]))
def rear(u,z):
    """u in [-1,1]: corner arcs occupy the outer part"""
    X=bw(YC)+crown(z); s=1 if u>0 else -1; a=abs(u)
    if a>.7: an=(1-a)/.3*pi/2; x=X-RC+RC*math.cos(an); y=YC-RC*math.sin(an)
    else: x=(X-RC)*a/.7; y=YC-RC-.014*(1-(a/.7)**2)
    return V3(s*x,y+shift(z),z)
U=[1,.94,.88,.82,.76,.70,.56,.40,.20,0]; U=U+[-u for u in U[-2::-1]]
parts.append(grid([[rear(u,z) for z in RZ] for u in U]))
add('Body','Paint',*merge(*parts),solid=.011,out=(0,-.75,.55),sharp=50,weld=2e-4)
for s in (-1,1):
    add('Body','Rubber',*tube([side(y,z,s) for y,z in fe]+[side(y,.90,s) for y in (-.80,-.92,-1.05)],.011,5),col=RUB)
    # arch lip and wheel house
    A=[AC[0]+AR*math.cos(a) for a in np.linspace(a0,pi-a0,15)]; B=[AC[1]+AR*math.sin(a) for a in np.linspace(a0,pi-a0,15)]
    add('Body','Paint',*tube([side(y,z,s)-V3(s*.002,0,0) for y,z in zip(A,B)],.007,4))
    add('Body','Trim',*grid([[V3(s*x,AC[0]+(y-AC[0])*k,AC[1]+(z-AC[1])*k) for y,z in zip(A[::2],B[::2])] for x,k in ((.648,1.0),(.47,1.03))]),solid=.006,out=V3(s*.55,-1.0,.25),col=BLK,uv='matte')
    P=[side(y,.665,s)+V3(s*.004,0,0) for y in (-.455,-.55,-.7,-.85,-1.0,-1.12,-1.2,-1.262)]+[rear(s*u,.665)+V3(s*.004*math.sin((u-.7)/.3*pi/2),-.004*math.cos((u-.7)/.3*pi/2),0) for u in (.94,.88,.82,.76,.70,.67)]
    add('Body','Trim',*sweep(P,rrect(.008,.030,.0035,1)),col=YEL,uv='semi',sharp=60)
# ---------------------------------------------------------------- rear details
def ry(z): return YC-RC-.014+shift(z)
RT=math.degrees(math.atan2(shift(.80)-shift(.50),.30)); RR_=rotx(-RT)
cz=.660; cy=ry(cz)+.002
add('Body','Paint',*box((0,cy,cz),(.60,.036,.30),.014,2,RR_))
for r in range(5):
    for s in (-1,1):
        z=.735-r*.036; o=V3(s*.145,cy,0)+RR_@V3(0,-.018,z-cz)+V3(0,0,cz)
        o[2]=cz+(RR_@V3(0,-.018,z-cz))[2]; o[1]=cy+(RR_@V3(0,-.018,z-cz))[1]
        w=.105; V=[V3(-w,-.0005,-.012),V3(w,-.0005,-.012),V3(w,-.0005,.012),V3(-w,-.0005,.012),V3(-w+.006,-.013,-.010),V3(w-.006,-.013,-.010)]
        add('Body','Paint',np.array(V)@RR_.T+o,[(3,2,5,4),(0,3,4),(1,5,2),(0,1,2,3)],sharp=30)
        V=[V3(-w+.008,-.0125,-.0105),V3(w-.008,-.0125,-.0105),V3(w-.002,.0,-.0125),V3(-w+.002,.0,-.0125),V3(-w+.008,-.0125,-.0125),V3(w-.008,-.0125,-.0125),V3(w-.002,.0,-.0145),V3(-w+.002,.0,-.0145)]
        add('Body','Trim',np.array(V)@RR_.T+o,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],col=(.004,.004,.004),uv='mt')
for s in (-1,1): # catches
    add('Body','Metal',*box(V3(s*.235,cy,cz)+RR_@V3(0,-.022,.115),(.045,.014,.022),.004,1,RR_),col=CHROME)
add('Body','Metal',*box(V3(0,cy,cz)+RR_@V3(0,-.030,-.118),(.12,.022,.016),.006,1,RR_),col=CHROME)
# tail lamps: housing + brake lens + indicator + clear strip
for s in (-1,1):
    o=V3(s*.435,ry(.66)+.004,.66)
    add('Body','Trim',*box(o,(.125,.040,.235),.012,1,RR_),col=BLK,uv='semi')
    add('Body','LightRear',*box(o+RR_@V3(0,-.020,.045),(.104,.026,.112),.010,1,RR_),col=(1,1,1),ao=False)
    add('Body','Trim',*box(o+RR_@V3(0,-.020,-.040),(.104,.024,.046),.009,1,RR_),col=AMBER,uv='gloss',ao=False)
    add('Body','Trim',*box(o+RR_@V3(0,-.020,-.087),(.104,.022,.034),.008,1,RR_),col=(.75,.75,.73),uv='gloss',ao=False)
    decal('Body','Trim',V3(s*.435,ry(.505)-.0035,.505),(1,0,0),(0,0,1),.12,.026,rect(0,336,128,32),t=.004)
decal('Body','Trim',V3(0,ry(.455)-.012,.456),(1,0,0),(0,0,1),.42,.098,rect(0,0,512,120),t=.004)
add('Body','Metal',*box((0,ry(.455)-.002,.456),(.36,.016,.06),.003,1),col=DARKM)
add('Body','Metal',*box((0,ry(.455)-.018,.515),(.11,.028,.018),.005,1),col=DARKM) # plate lamp
# bumper beam
P=[rear(u,.36)+V3(np.sign(u)*.018*(1 if abs(u)>.75 else .0),-.022,-.002) for u in (1,.94,.88,.82,.76,.70,.45,0,-.45,-.70,-.76,-.82,-.88,-.94,-1)]
P[0][1]+=.03; P[-1][1]+=.03
add('Body','Trim',*sweep(P,rrect(.034,.070,.014,1)),col=DGREY,uv='grain',sharp=50)
for s in (-1,1): decal('Body','Trim',V3(s*.30,rear(.35,.36)[1]-.0415,.358),(1,0,0),(0,0,1),.20,.030,rect(0,336,256,32),t=.003)
# ---------------------------------------------------------------- hood
wf=pchip([1.0,.6,.0,-.4,-1.3],[.905,.925,.97,1.0,1.0]); zt=pchip([1.0,.5,0,-.5,-1.1,-1.4],[1.672,1.712,1.738,1.738,1.705,1.68]); ZS=1.50
HOOPS=(.80,-.05,-.98)
def hbot(y): return .885+.580*sstep(-.64,-.34,y)
def sagf(y):
    for a,b in zip(HOOPS,HOOPS[1:]):
        if b<=y<=a: return math.sin(pi*(a-y)/(a-b))**2
    return 0
def hyr(z): return YC-RC-.014+.045+.20*(z-.9)
SIDE=[(s_,k) for s_ in (0,.28,.62)for k in (0,)]
HC=[('s',-1,0),('s',-1,.05),('s',-1,.35),('s',-1,.70)]+[('a',p) for p in (-90,-70,-54,-42,-28,0,28,42,54,70,90)]+[('s',1,.70),('s',1,.35),('s',1,.05),('s',1,0)]
def hxz(y,c,ins=0.):
    f=wf(y); sg=sagf(y)
    if c[0]=='s':
        zb=hbot(y); z=lerp(zb,ZS,c[2]); w=lerp(.652,.590,(z-.885)/.615)*f-ins; w-=.007*sg*sstep(.9,1.2,z)*math.sin(pi*min(1,(z-.885)/.615))
        if ins==0 and y<-.7: w-=.004*math.sin(z*31+y*9)*math.sin(pi*(z-.885)/.615)
        return c[1]*w,z
    n=2.7; s=math.sin(math.radians(c[1])); q=abs(math.cos(math.radians(c[1]))); r=(abs(s)**n+q**n)**(-1/n)
    z=ZS+(zt(y)-ins-ZS-.016*sg*q*(.75+.25*math.cos(3*s*pi)))*r*q; return (.590*f-ins-.004*sg)*r*s,z
def hood(st,c,off=0.):
    k,v=st
    if k=='f':
        x,_=hxz(.80,c); yf=.955-.155*min(1,abs(x)/.535)**3.5; y=lerp(yf,.50,v); x,z=hxz(y,c); 
        if v==0: z-=.006
    elif k=='y': y=v; x,z=hxz(y,c)
    elif k=='r':
        x,z=hxz(-.80,c); y=lerp(-.80,hyr(z)+.11,v); x,z=hxz(y,c)
    else: # rear corner, angle
        a=math.radians(v); x,z=hxz(-1.2,c,.11*(1-math.cos(a))); 
        if c==('s',-1,0) or c==('s',1,0): z=.885
        y=hyr(z)+.11*(1-math.sin(a))
    p=V3(x,y,z)
    if off:
        d=V3(x,0,max(0,z-1.45)*2.2); d/=max(np.linalg.norm(d),1e-6); p=p+d*off
    return p
ST=[('f',0),('f',.05),('f',.28),('f',.62),('f',1),('y',.30),('y',.12),('y',-.05),('y',-.20),('y',-.34),('y',-.41),('y',-.47),('y',-.53),('y',-.59),('y',-.65),('y',-.85),('r',1),('c',30),('c',60),('c',90)]
HG=[[hood(s,c) for c in HC] for s in ST]; ringO=HG[-1]
wc=V3(0,0,1.335); ww,wh=.31,.125
bottom=[V3(lerp(ringO[-1][0],ringO[0][0],t),hyr(.885),.885) for t in (.2,.35,.5,.65,.8)]
outer=list(ringO)+bottom
def winpt(p,g=0.):
    a=math.radians(225-360*p/24); f=lambda v:math.copysign(abs(v)**.42,v); x=(ww+g)*f(math.cos(a)); z=wc[2]+(wh+g)*f(math.sin(a)); return V3(x,hyr(z),z)
assert len(outer)==24; WL=[winpt(i) for i in range(24)]
RW=[]
for t in (0,.10,.45,1):
    row=[]
    for p,q in zip(outer,WL):
        z=lerp(p[2],q[2],t); row.append(V3(lerp(p[0],q[0],t),hyr(z),z))
    RW.append(row)
add('Body','Seat',*merge(grid(HG),grid(RW,cv=True)),solid=.009,out=(0,-.2,1.15),col=YEL,inner=('Seat',LINING),sharp=55,weld=2e-4,tag='hood')
# clear rear window + sewn frame
gl=[p+V3(0,.004,0) for p in WL]; add('Body','Glass',gl,[tuple(range(len(gl)))],out=(0,0,1.3),ao=False)
add('Body','Seat',*tube([winpt(i,.012)+V3(0,-.004,0) for i in range(24)],1,4,closed=True,flat=(.004,.013),up=(0,1,.2)),col=lin(60,50,38))
# hems, seams
hem=[HG[i][0] for i in range(len(ST))]+bottom[::-1]+[HG[i][-1] for i in range(len(ST)-1,-1,-1)]
add('Body','Seat',*tube(hem,.0085,4),col=YELD)
add('Body','Seat',*tube([p+V3(0,-.002,-.003) for p in HG[0]],.0105,5),col=YELD)
def seam(P,w=.013,c=YELD): add('Body','Seat',*tube(P,1,4,flat=(.0035,w),up=None),col=c)
def seamsweep(P,up,w=.011,c=YELD):
    T,Uv=frames(P); R=[]
    for p,t,u in zip(P,T,up):
        u=np.array(u)-t*(np.array(u)@t); u/=np.linalg.norm(u); q=np.cross(t,u); R.append([p+q*w-u*.002,p+u*.0045,p-q*w-u*.002])
    add('Body','Seat',*loft(R),col=c)
def hn(p): return V3(p[0]*(.25 if p[2]>1.6 else 1),0,max(0,p[2]-1.45)*3.2)
for st in (('f',.28),('y',-.05),('y',-.65),('r',1)):
    P=[hood(st,c) for c in HC]; seamsweep(P,[hn(p) for p in P])
for i in (HC.index(('a',-54)),HC.index(('a',54))):
    P=[HG[j][i] for j in range(1,17)]; seamsweep(P,[V3(.7*np.sign(P[0][0]),0,1)]*len(P),.009)
for s in (-1,1): # rolled-up side curtain held by two straps
    P=[]
    for y in (.44,.40,.22,.02,-.16,-.31,-.35):
        x,z=hxz(y,('s',1,0),.026); P.append(V3(s*x,y,1.468+.004*math.sin(y*23)-.006*sagf(y)))
    add('Body','Seat',*tube(P,[.012,.026,.029,.027,.029,.026,.012],8),col=lin(214,158,26))
    for i in (2,4): add('Body','Seat',*tube([P[i]+V3(0,-.011,0),P[i]+V3(0,.011,0)],.0315,8),col=lin(70,48,30))
# header board between screen frame and hood, sign
hp=[-50,-44,-39,-30,-20,-10,0,10,20,30,39,44,50]
H0=[cowl(p,1.60) for p in hp]; H1=[]
for q in H0:
    x=q[0]*1.10; H1.append(V3(x,.905-.135*(abs(x)/.535)**3.5,min(1.665,ZS+(zt(.8)-ZS)*(1-min(.999,(abs(x)/.545))**2.7)**(1/2.7)-.010)))
add('Body','Trim',*grid([[lerp(a,b,t) for t in (0,.5,1)] for a,b in zip(H0,H1)]),solid=.008,out=(0,0,1.6),col=DGREY,uv='grain')
a=lerp(H0[len(hp)//2],H1[len(hp)//2],.5); d=H1[len(hp)//2]-H0[len(hp)//2]
decal('Body','Trim',a+V3(0,.006,.0),(-1,0,0),d/np.linalg.norm(d),.40,.056,rect(0,376,512,96),t=.008)
# ---------------------------------------------------------------- windscreen
zz=np.linspace(.985,1.60,4); fr=[cowl(p,.985) for p in hp]+[cowl(PP,z) for z in zz[1:-1]]+[cowl(p,1.60) for p in hp[::-1]]+[cowl(-PP,z) for z in zz[1:-1][::-1]]
add('Body','Paint',*tube(fr,.017,6,closed=True))
q=[cowl(p*.965,z) for p,z in [(p,1.003) for p in hp]]+[cowl(PP*.965,z) for z in zz[1:-1]]+[cowl(p*.965,1.582) for p in hp[::-1]]+[cowl(-PP*.965,z) for z in zz[1:-1][::-1]]
add('Body','Rubber',*tube(q,.0095,5,closed=True),col=RUB)
add('Body','Glass',*grid([[cowl(p*.965,z) for z in np.linspace(1.003,1.582,3)] for p in hp]),out=(0,0,1.2),ao=False)
# wiper
w0=cowl(9,1.0,.010); w1=cowl(-14,1.27,.018)
add('Body','Metal',*lathe([(-.03,.014),(.012,.014),(.016,.010)],10,cowl(9,.985,0),cowl(9,.985,.02)-cowl(9,.985,0),cap=True),col=DARKM)
add('Body','Metal',*tube(crom([cowl(9,.985,.014),cowl(5,1.05,.024),w1],3),.0042,5),col=DARKM)
add('Body','Rubber',*sweep([cowl(lerp(-29,1,t),lerp(1.215,1.315,t),.010) for t in np.linspace(0,1,7)],rrect(.010,.008,.002,1),up=(0,1,.3)),col=RUB)
# mirrors
for s in (-1,1):
    p=cowl(s*PP,1.13); m=V3(s*.612,p[1]+.030,1.205)
    add('Body','Metal',*tube(crom([p,p+V3(s*.05,.03,.01),m+V3(0,.012,-.02),m+V3(0,.012,.0)],3),.0055,6),col=DARKM)
    R=rotz(-s*12); O=[(math.copysign(abs(math.cos(a))**.7,math.cos(a))*.046,math.copysign(abs(math.sin(a))**.7,math.sin(a))*.068) for a in np.linspace(0,2*pi,12,endpoint=False)]
    V,F=loft([[R@V3(x*k,y,z*k)+m for x,z in O] for y,k in ((.026,.45),(.022,.75),(.008,.98),(-.006,1),(-.010,.95))]); add('Body','Trim',V,F,col=BLK,uv='semi',sharp=50)
    V,F=loft([[R@V3(x*.88,y,z*.88)+m for x,z in O] for y in (-.006,-.0118)]); add('Body','Metal',V,F,col=(.95,.96,.97),uv='mirror',tag='mirror',ao=False)
# ---------------------------------------------------------------- tubular frame under the hood
def hin(y,d=.024):
    P=[]
    for c in HC:
        if c[0]=='a': x,z=hxz(y,c,d); P.append(V3(x,y,z))
    return P
for y,zb in ((-.05,.345),(-.98,.885)):
    A=hin(y); lo=[V3(-(bw(y)-.026),y,zb),V3(-(bw(y)-.03),y,.9 if zb<.5 else 1.1),V3(A[0][0]-.002,y,1.35)]; P=lo+A+[V3(-p[0],p[1],p[2]) for p in lo[::-1]]
    add('Body','Metal',*tube(P,.0145,6),col=lin(74,78,80))
for c in (-57,0,57):
    P=[]
    for y in (.80,.55,.25,-.05,-.35,-.65,-.98):
        x,z=hxz(y,('a',c),.036); P.append(V3(x,y,z))
    add('Body','Metal',*tube(P,.0105,6),col=lin(74,78,80))
# grab handles strap
# ---------------------------------------------------------------- partition, seats
yp=-.072; W=.560
add('Body','Paint',*box((0,yp,.525),(2*W,.022,.40),.008,1))
for r in range(3): add('Body','Paint',*box((-.36+.36*r,yp-.010,.525),(.29,.016,.27),.007,1)) # pressed panels
RAIL=lin(74,78,80)
for z in (.80,1.10): add('Body','Metal',*tube([V3(x,-.05,z) for x in np.linspace(-.585,.585,2)],.0125,6),col=RAIL)
for x in (-.40,-.20,0,.20,.40): add('Body','Metal',*tube([V3(x,-.05,.80),V3(x,-.05,1.10)],.0065,6),col=RAIL)
for x in (-.52,.52): add('Body','Metal',*tube([V3(x,-.05,.71),V3(x,-.05,.80)],.010,6),col=RAIL)
# right-hand safety bar of the passenger opening
P=crom([V3(.578,-.05,.62),V3(.602,-.10,.625),V3(.612,-.28,.63),V3(.606,-.42,.63),V3(.600,-.47,.62)],2); add('Body','Metal',*tube(P,.0125,6),col=CHROME)
# driver seat
add('Body','Paint',*box((0,.165,.46),(.50,.33,.27),.03,2),col=(.8,.8,.8)); add('Body','Metal',*box((0,.332,.50),(.10,.010,.022),.004,1),col=CHROME)
pad('Body',.60,.40,.120,5,(0,.165,.592),rows=3,cols=3,col=MAROON,pipe=PIPE,groove=.012)
pad('Body',.56,.27,.060,4,(0,-.036,.955),rot=rotz(180)@rotx(80),rows=2,cols=3,col=MAROON,pipe=PIPE,groove=.010)
# passenger bench
add('Body','Paint',*box((0,-.525,.465),(1.20,.024,.27),.008,1)); 
for x in (-.36,0,.36): add('Body','Paint',*box((x,-.513,.465),(.30,.014,.17),.006,1))
pad('Body',1.205,.57,.135,7,(0,-.790,.592),rows=3,cols=3,col=MAROON,pipe=PIPE,groove=.014,puff=.014)
pad('Body',1.16,.52,.090,7,(0,-1.115,.985),rot=rotz(180)@rotx(77),rows=3,cols=3,col=MAROON,pipe=PIPE,groove=.013,puff=.014,cross=[.74])
# parcel shelf behind the bench
add('Body','Trim',*box((0,-1.21,.895),(1.20,.16,.014),.004,1),col=DGREY,uv='grain')
# ---------------------------------------------------------------- dash
cx=[x for x in np.linspace(-1,1,17)]
def cin(x,z): # inner cowl y at x
    lo,hi=0,90
    for _ in range(24):
        m=(lo+hi)/2
        if cowl(m,z)[0]<abs(x): lo=m
        else: hi=m
    return cowl(lo,z)[1]
D=[]
for t in cx:
    x=t*.505; yi=cin(x,.955)-.016; yb=.800-.02*abs(t)**3; D.append([V3(x,yi,.958),V3(x,lerp(yi,yb,.6),.955),V3(x,yb+.012,.950),V3(x,yb-.003,.942),V3(x,yb-.006,.93),V3(x,yb-.004,.852),V3(x,yb+.006,.845),V3(x,yb+.02,.850),V3(x,yb+.02,.93),V3(x,yi,.93)])
add('Body','Trim',*loft(D),col=DGREY,uv='grain',sharp=60)
# instrument binnacle
R=rotx(-28); o=V3(0,.835,1.018)
V,F=loft([[R@V3(x*k,y,z*k)+o for x,z in rrect(.24,.135,.055,3)] for y,k in ((.075,.55),(.055,.85),(.01,1.0),(-.038,1.03),(-.045,1.0),(-.045,.93),(-.030,.90))]); add('Body','Trim',V,F,col=BLK,uv='semi',sharp=50)
def disc(o,R,r,rc,n=28,**k):
    P=[(math.cos(2*pi*i/n),math.sin(2*pi*i/n)) for i in range(n)]; u0,v0,u1,v1=rc; mu,mv=(u0+u1)/2,(v0+v1)/2
    V=[R@V3(x*r,0,z*r)+o for x,z in P]+[R@V3(x*r,.006,z*r)+o for x,z in P]; F=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    uv=[[(mu+x*(u1-u0)/2,mv+z*(v1-v0)/2) for x,z in P]]+[[(mu,mv)]*n]+[[(mu,mv)]*4]*n
    return add('Body','Trim',V,F,uvf=uv,**k)
do=R@V3(-.045,-.034,0)+o; disc(do,R,.054,rect(514,2,252,252),ao=False,tag='dial')
add('Body','Metal',*lathe([(0,.058),(.006,.058),(.008,.055),(.006,.052),(0,.052)],20,do,R@V3(0,-1,0),closed_prof=True),col=CHROME)
for i,cc in enumerate((lin(40,150,60),lin(230,140,20),lin(40,80,200))): add('Body','Trim',*lathe([(-.004,.0085),(.004,.0085),(.006,.006)],8,R@V3(.060,-.031,.032-.030*i)+o,R@V3(0,-1,0),cap=True),col=cc,uv='gloss',ao=False)
add('Body','Metal',*lathe([(-.004,.013),(.006,.013),(.008,.011),(.008,.0002)],12,R@V3(.088,-.031,-.028)+o,R@V3(0,-1,0)),col=CHROME)
# fare meter on its own bracket (left of the dash, facing driver)
mo=V3(-.300,.835,1.075); MR=rotz(-14)@rotx(-10)
add('Body','Trim',*box(mo,(.176,.075,.132),.010,1,MR),col=lin(34,36,40),uv='semi')
e=mo+MR@V3(0,-.0385,0); decal('Body','Trim',e,MR@V3(1,0,0),MR@V3(0,0,1),.156,.114,rect(768,0,256,192),t=.004,ao=False,tag='meter')
add('Body','Metal',*box(mo+V3(0,.004,-.088),(.05,.03,.09),.004,1,MR),col=DARKM)
add('Body','Trim',*lathe([(-.01,.012),(.02,.012),(.024,.009)],10,mo+MR@V3(.05,0,.066),MR@V3(0,0,1),cap=True),col=lin(190,30,24),uv='semi')
decal('Body','Trim',V3(.30,.800-.0095,.900),(1,0,0),(0,.02,1),.125,.062,rect(512,264,256,128),t=.003)
# pedal
add('Body','Metal',*tube([V3(.20,.66,.45),V3(.20,.615,.405)],.007,6),col=DARKM); add('Body','Rubber',*box((.20,.605,.40),(.075,.016,.055),.005,1,rotx(-30)),col=RUB)
# ---------------------------------------------------------------- underside: engine, silencer, arms, mudflaps
EN=(.30,.30,.29)
add('Body','Metal',*box((0,-1.04,.300),(.34,.30,.20),.03,1),col=EN); add('Body','Metal',*box((.10,-1.20,.36),(.20,.16,.16),.02,1),col=EN)
for i in range(4): add('Body','Metal',*box((.10,-1.20,.31+i*.034),(.235,.19,.010),.003,1),col=EN)
for s in (-1,1):
    add('Body','Metal',*tube([V3(s*.15,-1.0,.255),V3(s*.545,-1.0,.232)],.018,8),col=DARKM); add('Body','Rubber',*lathe([(0,.040),(.02,.044),(.03,.032),(.045,.038),(.055,.026),(.07,.030),(.08,.02)],10,V3(s*.16,-1.0,.255),(s,0,0),cap=True),col=RUB)
    add('Body','Metal',*sweep([V3(s*.40,-.60,.300),V3(s*.42,-.78,.285),V3(s*.485,-1.0,.232),V3(s*.485,-1.05,.232)],rrect(.035,.060,.010,1)),col=DARKM)
    add('Body','Metal',*lathe([(0,.0002),(0,.024),(.03,.024)]+[(.04+.027*i,.036 if i%2 else .028) for i in range(7)]+[(.23,.02),(.27,.02)],7,V3(s*.43,-.90,.27),(0,.12,1),cap=True),col=DARKM)
    # mudflap with a formed bend
    G=[[V3(s*.575+x,-1.268-.012*(1-t)+.03*t*t,lerp(.345,.105,t)) for t in (0,.35,.7,1)] for x in (-.075,0,.075)]
    add('Body','Rubber',*grid(G),solid=.006,out=(s*.575,-.9,.2),col=RUB)
add('Body','Metal',*lathe([(-.17,.0002),(-.17,.040),(-.155,.055),(.155,.055),(.17,.040),(.17,.0002)],14,V3(-.20,-1.235,.262),(1,0,.0)),col=(.33,.31,.29))
add('Body','Metal',*tube(crom([V3(-.08,-1.10,.24),V3(-.03,-1.16,.235),V3(-.03,-1.235,.255)],3),.017,8),col=(.36,.31,.27))
P=crom([V3(-.355,-1.235,.262),V3(-.405,-1.25,.258),V3(-.43,-1.31,.250),V3(-.432,-1.385,.245)],3); add('Body','Metal',*lathe([(0,.0165),(.05,.0165),(.05,.0125),(.0,.0125)],10,P[-1]+V3(0,.045,0),(0,-1,0),closed_prof=True),col=CHROME); add('Body','Metal',*tube(P[:-1],.015,8),col=CHROME)
# ================================================================ STEERING (authored in world space, stored relative to the raked pivot)
RAKE=22; tr=math.tan(math.radians(RAKE)); ax=lambda z:V3(0,.64+(1.02-z)*tr,z); PIV=ax(.60); AXU=V3(0,-math.sin(math.radians(RAKE)),math.cos(math.radians(RAKE))); RS=rotx(RAKE); HUB=V3(0,1.0,.23)
hb=lambda *a,**k: add('Handlebar',*a,**k)
hb('Metal',*tube([ax(1.0),ax(.505)],.019,10),col=RAIL)
hb('Rubber',*lathe([(0,.050),(.012,.050),(.018,.038),(.026,.042),(.034,.032),(.044,.035),(.056,.021)],10,ax(.585),AXU,cap=True),col=RUB)
o=ax(1.02)
V,F=loft([[o+RS@V3(x*k,y*k,z) for x,y in rrect(.17,.115,.045,3)] for z,k in ((-.050,.55),(-.040,.80),(-.012,1.0),(.020,1.0),(.036,.93),(.042,.80))]); hb('Trim',V,F,col=BLK,uv='semi',sharp=50)
hb('Trim',*lathe([(0,.018),(.006,.018),(.009,.014)],12,o+RS@V3(0,-.0,.040),AXU,cap=True),col=lin(200,150,30),uv='semi')
GP={}
for s in (-1,1):
    f=lambda x,y,z: o+RS@V3(s*x,y,z)
    P=crom([f(.05,0,0),f(.13,.012,.012),f(.20,-.002,.022),f(.265,-.030,.024),f(.40,-.072,.020)],2); hb('Metal',*tube(P,.011,7),col=CHROME)
    a,b=f(.262,-.0285,.024),f(.40,-.072,.020); d=(b-a)/np.linalg.norm(b-a); L=np.linalg.norm(b-a); GP[s]=lerp(a,b,.52)
    prof=[(0,.0195),(.004,.0195),(.006,.0165)]
    for i in range(3): h=.022+i*.034; prof+=[(h,.0164),(h+.012,.0184)]
    prof+=[(L-.012,.0175),(L-.010,.021),(L+.001,.020)]
    hb('Rubber',*lathe(prof,9,a,d,cap=True),col=RUB,sharp=50)
    hb('Trim',*box(lerp(f(.20,-.002,.022),f(.265,-.030,.024),.55),(.062,.044,.046),.010,1,RS@rotz(-s*20)),col=BLK,uv='semi')
    c0=lerp(f(.20,-.002,.022),f(.265,-.030,.024),.55)
    for i,cc in enumerate((lin(190,40,30) if s>0 else lin(220,150,20),GREY)): hb('Trim',*box(c0+RS@V3(-.012+.024*i,-.010,.026),(.014,.016,.010),.003,1,RS),col=cc,uv='semi')
    # lever: perch, blade with ball end
    hb('Metal',*box(c0+RS@V3(s*.012,.030,.0),(.034,.036,.024),.006,1,RS@rotz(-s*20)),col=DARKM)
    P=crom([c0+RS@V3(s*.012,.040,.0),c0+RS@V3(s*.055,.046,-.002),c0+RS@V3(s*.11,.022,-.004),c0+RS@V3(s*.165,.012,-.004)],2); hb('Metal',*tube(P,[.0065,.008,.008,.0075,.0068,.006,.009][:len(P)],6),col=CHROME)
    hb('Rubber',*tube(crom([c0+RS@V3(0,.045,.0),c0+RS@V3(-s*.05,.10,.01),c0+RS@V3(-s*.13,.085,-.05),ax(.90)+V3(s*.02,.01,0)],3),.0042,4),col=RUB)
# fork
cr=ax(.515); hb('Metal',*box(cr,(.225,.055,.030),.010,1,RS),col=DARKM)
for s in (-1,1):
    P=crom([cr+V3(s*.100,0,0),V3(s*.102,.862,.40),V3(s*.102,.872,.28),V3(s*.102,.888,.185)],2); hb('Metal',*tube(P,1,7,flat=(.020,.014),up=(0,1,.3)),col=RAIL)
    hb('Metal',*sweep([V3(s*.102,.880,.186),V3(s*.102,.94,.200),V3(s*.102,1.0,.23),V3(s*.102,1.018,.24)],rrect(.020,.034,.008,1)),col=RAIL)
    hb('Metal',*lathe([(-.018,.018),(.018,.018),(.021,.014)],10,V3(s*.102,.888,.187),(s,0,0),cap=True),col=CHROME)
    hb('Metal',*lathe([(-.018,.017),(.012,.017),(.018,.013),(.026,.009)],8,HUB+V3(s*.102,0,0),(s,0,0),cap=True),col=CHROME)
    a=V3(s*.128,.955,.205); b=cr+V3(s*.120,.020,-.005); d=b-a; L=np.linalg.norm(d)
    prof=[(0,.012),(.02,.012),(.022,.021)]+[(.030+(L-.075)*i/10,.0235 if i%2 else .0165) for i in range(11)]+[(L-.04,.021),(L-.035,.013),(L,.013)]
    hb('Metal',*lathe(prof,6,a,d,cap=True),col=lin(196,150,30),sharp=70)
    hb('Metal',*tube([V3(s*.095,.955,.205),V3(s*.142,.955,.205)],.007,6),col=DARKM)
# mudguard
MR_=.264; G=[]
for a in np.linspace(12,186,14):
    a=math.radians(a); row=[]
    for u in (-1,-.95,-.70,0,.70,.95,1):
        r=MR_-.030*abs(u)**4-.0*u; r-= .012 if abs(u)==1 else 0; row.append(HUB+V3(u*.078,r*math.cos(a),r*math.sin(a)))
    G.append(row)
hb('Paint',*grid(G),solid=.005,out=tuple(HUB),sharp=55)
for s in (-1,1): hb('Metal',*tube([HUB+V3(s*.100,.0,.0),HUB+V3(s*.082,.10,.20)],.0055,6),col=DARKM); hb('Metal',*tube([HUB+V3(s*.100,.0,.0),HUB+V3(s*.082,-.205,.115)],.0055,6),col=DARKM)
G=[[HUB+V3(x,-.262-.01*t,-.028-.085*t) for t in (0,.5,1)] for x in (-.065,0,.065)]; hb('Rubber',*grid(G),solid=.005,out=tuple(HUB),col=RUB)
# ================================================================ WHEELS
def wheel(node,hub,s,n=21):
    """s: side of the dished face"""
    prof=[(.040,.106),(.050,.128),(.0530,.170),(.049,.205),(.037,.2245),(.0235,.2283),(.0185,.2220),(.0135,.2297)]
    prof=prof+[(-h,r) for h,r in prof[::-1]]; w=lambda m,VF,**k: add(node,m,VF[0]+hub,VF[1],**k)
    w('Rubber',lathe(prof,n,closed_prof=True),col=RUB,sharp=40)
    K=13
    for q in (-1,1):
        for i in range(K): # shoulder lugs
            a=2*pi*(i+(.5 if q>0 else 0))/K; da=.085; P=[]
            for h,r in ((.0275,.2290),(.0520,.2045)):
                for e in (-da,da): P.append(V3(q*h,r*math.cos(a+e+.05*q),r*math.sin(a+e+.05*q)))
            for h,r in ((.0265,.221),(.0500,.190)):
                for e in (-da*1.15,da*1.15): P.append(V3(q*h,r*math.cos(a+e+.05*q),r*math.sin(a+e+.05*q)))
            w('Rubber',(np.array(P),[(0,1,3,2),(0,2,6,4),(1,5,7,3),(0,4,5,1),(2,3,7,6),(4,6,7,5)]),col=RUB,sharp=30)
    # rim barrel
    b=[(.046,.110),(.049,.116),(.046,.1185),(.041,.109),(-.041,.109),(-.046,.1185),(-.049,.116),(-.046,.110),(-.034,.099),(.034,.099)]
    w('Metal',lathe(b,n,closed_prof=True),col=STEEL,sharp=40)
    D=[(.020,.100),(.024,.092),(.020,.086),(.020,.069),(.027,.061),(.027,.0002)] ; m=16
    G=[[V3(s*h,r*math.cos(2*pi*k/m),r*math.sin(2*pi*k/m)) for k in range(m)] for h,r in D]
    V,F=grid(G,cv=True,skip=lambda i,j: i==2 and j%4 in (1,2)); add(node,'Metal',V+hub,F,solid=.006,out=V3(-s*.3,0,0)+hub,col=STEEL,sharp=40)
    w('Metal',lathe([(-.050,.0002),(-.050,.030),(-.02,.052),(.012,.052)],10,ax=(s,0,0),cap=False),col=DARKM)
    w('Metal',lathe([(.030,.024),(.046,.024),(.052,.018),(.053,.0002)],10,ax=(s,0,0)),col=CHROME)
    for i in range(4):
        a=2*pi*i/4+.4; w('Metal',lathe([(.024,.0075),(.036,.006)],5,V3(0,.053*math.cos(a),.053*math.sin(a)),(s,0,0),cap=True),col=CHROME)
    w('Rubber',tube([V3(s*.030,.0,.094),V3(s*.044,.0,.082)],.0035,5),col=RUB)
XR=.575; HRL,HRR=V3(-XR,-1.0,.23),V3(XR,-1.0,.23)
wheel('WheelF',HUB,-1); wheel('WheelRL',HRL,-1); wheel('WheelRR',HRR,1)
exec(open(os.path.join(HERE,'finish.py')).read())
