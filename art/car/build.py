"""Original Indian hatchback. Run: /home/claude/venvs/blender/bin/python art/car/build.py  (reuses art/auto/kit.py)
Blender space: +Y front, +X right, Z up, origin on the ground at the wheelbase centre. Right-hand drive."""
import sys, os
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,os.path.join(os.path.dirname(HERE),'auto'))
import kit; from kit import *
import time
T0=time.time(); ROOT=os.path.dirname(os.path.dirname(HERE)); pi=math.pi
def uvmap(m,p,uv):
    if m=='Trim' and uv in('box','grain'): return (.75+p[0]*.115,.25+(p[1]-.6)*.115)
    if m=='Trim' and uv=='matte': return (.25+p[0]*.115,.25+(p[1]-.6)*.115)
    if m=='LightFront': return (.5+p[0]*.004,.5+p[1]*.004)
    return _uv(m,p,uv)
_uv=kit.uvmap; kit.uvmap=uvmap
BLK=lin(30,30,32); SATIN=lin(20,20,22); DGREY=lin(52,53,56); RUB=lin(38,37,37); STEEL=(.62,.62,.61); DARKM=(.20,.20,.20); CHROME=(.86,.86,.85)
AMBER=lin(255,132,8); ALLOY=(.70,.71,.72); DASH=lin(58,58,62); BEIGE=lin(176,162,138); LINER=lin(190,184,170); SEAT=lin(70,72,80); SEATL=lin(150,136,112); BRASS=lin(222,172,78); CARPET=lin(46,45,46)
YEL=lin(246,186,22)
def pchip(xs,ys):
    xs=np.array(xs,float); ys=np.array(ys,float)
    if xs[0]>xs[-1]: xs,ys=xs[::-1],ys[::-1]
    h=np.diff(xs); d=np.diff(ys)/h; m=np.zeros(len(xs)); m[0],m[-1]=d[0],d[-1]
    for i in range(1,len(xs)-1): m[i]=0 if d[i-1]*d[i]<=0 else 3*(h[i]+h[i-1])/((2*h[i]+h[i-1])/d[i-1]+(h[i]+2*h[i-1])/d[i])
    def f(x):
        x=min(max(x,xs[0]),xs[-1]); i=min(max(int(np.searchsorted(xs,x))-1,0),len(h)-1); t=(x-xs[i])/h[i]
        return ys[i]*(2*t**3-3*t*t+1)+h[i]*m[i]*(t**3-2*t*t+t)+ys[i+1]*(-2*t**3+3*t*t)+h[i]*m[i+1]*(t**3-t*t)
    return f
# ================================================================ SURFACES
AF,AB=1.20,-1.20; ZA=.30; AR=.338; ZW=.29; XT=.725
W=pchip([.16,.21,.27,.42,.56,.70,.735,.78,.90,1.0],[.755,.785,.805,.799,.808,.820,.8215,.813,.803,.797])
zs=pchip([-1.83,-1.5,-1.0,-.3,.3,.66,1.0,1.42,1.6],[.992,.990,.975,.946,.920,.902,.856,.778,.752])
Yn=pchip([.16,.21,.30,.45,.60,.70,.78],[1.785,1.825,1.850,1.858,1.846,1.810,1.755]); Yr=pchip([.16,.21,.32,.50,.56,.60,.75,.95,1.0],[-1.735,-1.785,-1.825,-1.830,-1.822,-1.800,-1.788,-1.748,-1.735])
FE,RE,NF,NR=.75,-.90,3.0,3.8; RS=.055
def roll(z,s): d=max(0,min(1,(z-(s-RS))/RS)); return RS*(1-math.sqrt(1-d*d))
def flare(y,z):
    r=min(math.hypot(y-AF,z-ZA),math.hypot(y-AB,z-ZA)); return .011*math.exp(-((r-AR)/.034)**2)
def X(y,z):
    w=W(z)-roll(z,zs(y))+flare(y,z)
    if y>FE: t=min(1,(y-FE)/(Yn(z)-FE)); w*=max(0,1-t**NF)**(1/NF)
    if y<RE: t=min(1,(RE-y)/(RE-Yr(z))); w*=max(0,1-t**NR)**(1/NR)
    return w
def S(y,z,s=1,off=0.): return V3(s*(X(y,z)+off),y,z)
def plan(phi,z,front=True):
    n=NF if front else NR; w=W(z)-(roll(z,.752) if front else 0); s,c=math.sin(phi),math.cos(phi); r=(abs(s)**n+abs(c)**n)**(-1/n)
    return V3(w*r*s,FE+(Yn(z)-FE)*r*c if front else RE+(Yr(z)-RE)*r*c,z)
def phiat(y,z,front=True):
    lo,hi=0,pi/2
    for _ in range(30):
        m=(lo+hi)/2; q=plan(m,z,front)[1]
        if (q>y) if front else (q<y): lo=m
        else: hi=m
    return lo
SEAM=1.56; RSEAM=-1.56
def F(c,z): return plan(c*phiat(SEAM,z),z)
def B(c,z): return plan(c*phiat(RSEAM,z,False),z,False)
OUT=lambda c:(0,max(-1.0,min(1.0,c[1]*.75)),.55)
def paint(VF,**k):
    k.setdefault('solid',.010); k.setdefault('out',OUT); k.setdefault('sharp',38); k.setdefault('inner',('Trim',BLK)); return add('Body',k.pop('mat','Paint'),*VF,weld=2e-4,**k)
def mir(VF): V,Fc=VF; return np.asarray(V)*V3(-1,1,1),[f[::-1] for f in Fc]
def both(fn):
    for s in (1,-1): fn(s)
# ---------------------------------------------------------------- hood
CC=[0,.16,.32,.46,.58,.69,.79,.89,1.0]; TY=[1.515,1.465,1.42]; G=.0045
Xe=lambda y:X(y,zs(y))
zc=pchip([0,.04,.10,.22,.40,.60,.80,1],[.706,.742,.768,.803,.845,.885,.918,.940])
def hx(k): # front x of column k
    return F(CC[k],.72)[0] if k<9 else X(TY[k-9],.745)
HX=[hx(k) for k in range(12)]; HU=[x/HX[-1] for x in HX]
def hz(k,w): a=HU[k]**2.4; return zc(w)*(1-a)+zs(lerp(1.42,.665,w))*a
Z7=[hz(k,0) for k in range(12)]
def hoodp(k,w,s=1):
    e=F(CC[k],Z7[k]) if k<9 else S(TY[k-9],Z7[k]); ye=lerp(1.42,.665,w); u=HU[k]
    x=lerp(e[0],u*Xe(1.42),min(1,w*8))*(Xe(ye)/Xe(1.42)); y=lerp(e[1],.895-.23*u**2.2,w)
    z=hz(k,w)+.007*math.exp(-((u-.52)/.10)**2)*min(1,w*6)*(1-w*.5)
    if k==11: x-=G
    return V3(s*x,y,z)
WW=[0,.035,.09,.19,.34,.52,.72,.90,1]
hood=[[hoodp(k,w,-1) for w in WW] for k in range(11,0,-1)]+[[hoodp(k,w) for w in WW] for k in range(12)]
paint(grid(hood),out=(0,1.1,.3))
for s in (-1,1): add('Body','Trim',*sweep([hoodp(11,w,s)+V3(s*.002,0,-.013) for w in (0,.09,.19,.34,.52,.72,.90,1)],rrect(.030,.004,0,0)),col=(.006,.006,.006),uv='mt',ao=False)
# ---------------------------------------------------------------- front bumper + fascia
z6=[.612,.610,.606,.602,.604,.611,.620,.629,.638]; z6t=[.660,.700,.752]
FR=[.170,.205,.250,.262,.375,.387,.440,.520]            # rows below row 6
def frow(k): return FR+[z6[k]-G]
cols=list(range(8,0,-1)); allc=[(-1,k) for k in cols]+[(1,k) for k in range(0,9)]
def fpt(s,k,z,off=0.): p=F(CC[k],z); p=p*V3(s,1,1); n=V3(p[0],(p[1]-.9)*1.0,0); n/=np.linalg.norm(n); return p+n*off
Fg=[[fpt(s,k,z) for z in frow(k)] for s,k in allc]
IN=lambda i,j: j in (3,) and abs(i-8+.5)<5             # lower intake opening
# the seam side pieces around the arch
a40=math.radians(40); aL=math.asin((FR[0]-ZA)/AR)
def bside(s,front=True):
    cy=AF if front else AB; sg=1 if front else -1; rows=(frow(8) if front else RRW); y1=SEAM if front else RSEAM; n=len(rows); R=[]
    lo=math.asin((rows[0]-ZA)/AR)
    for t in (0,.12,.45,1):
        row=[]
        for j,z in enumerate(rows):
            a=lerp(lo,a40,(z-rows[0])/(rows[-1]-rows[0])); ay,az=cy+sg*AR*math.cos(a),ZA+AR*math.sin(a); row.append(S(lerp(ay,y1,t),lerp(az,z,t),s))
        R.append(row)
    return grid(R)
Fv,Ff=grid(Fg,skip=lambda i,j:IN(i,j)); nr=len(FR)+1
lowF=lambda i,j: j<2
paint(merge((Fv,[f for q,f in enumerate(Ff)]),bside(1),bside(-1)))
# lower valance strip in scuffed grained plastic, wraps the whole nose
def lip(front):
    fn=(lambda s,c,z,o:(F(c,z)*V3(s,1,1)+V3(0,o,0))) if front else (lambda s,c,z,o:(B(c,z)*V3(s,1,1)-V3(0,o,0)))
    R=[]; cs=[1,.85,.69,.46,.25,0]
    for s,c in [(-1,c) for c in cs]+[(1,c) for c in cs[-2::-1]]:
        b=fn(s,c,.21,0); e=c**6*.0; zt=.246 if front else .285; o=.010*(1-c**8)
        R.append([fn(s,c,.165,o-.014),fn(s,c,.172,o+.004),fn(s,c,(zt+.18)/2,o+.007),fn(s,c,zt-.010,o+.005),fn(s,c,zt,o-.012)])
    add('Body','Trim',*grid(R),solid=.006,out=OUT,col=BLK,uv='grain',sharp=60)
lip(True)
# lower intake: recess box and three slats
def recess(pts,depth,mat='Trim',col=(.012,.012,.012),d=V3(0,-1,0),**k):
    """pts: closed ring; a dark bucket behind an opening"""
    P=[np.array(p) for p in pts]; c=sum(P)/len(P); b=[c+(p-c)*.93+d*depth for p in P]; n=len(P)
    return add('Body',mat,P+b,[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]+[tuple(range(n,2*n))],out=tuple(c+d*(-3)),col=col,uv='mt',**k)
def toward(chunkpts): pass
ik=[(-1,4),(-1,3),(-1,2),(-1,1),(1,0),(1,1),(1,2),(1,3),(1,4)]
ring=[fpt(s,k,FR[3],-.002) for s,k in ik]+[fpt(s,k,FR[4],-.002) for s,k in ik[::-1]]
def bucket(ring,depth,d,col=(.012,.012,.012),shrink=.93,mat='Trim',uv='mt'):
    P=[np.array(p) for p in ring]; c=sum(P)/len(P); b=[c+(p-c)*shrink+d*depth for p in P]; n=len(P); V=P+b
    f0=[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]; m=n//2; f1=[(n+i,n+i+1,n+n-2-i,n+n-1-i) for i in range(m-1)]
    # orientation: the back wall must face the viewer (-d)
    q=[V[k] for k in f1[len(f1)//2]]; nn=np.cross(q[1]-q[0],q[2]-q[0]); f=f0+f1
    ch=add('Body',mat,V,f,col=col,uv=uv,sharp=30)
    q=ch.F[-1]; nn=np.cross(ch.V[q[1]]-ch.V[q[0]],ch.V[q[2]]-ch.V[q[0]])
    if nn@d>0: ch.F=[g[::-1] for g in ch.F]; ch.UV=[u[::-1] for u in ch.UV]; ch.N=-ch.N
    return ch
bucket(ring,.05,V3(0,-1,0))
for z in (.292,.319,.346): add('Body','Trim',*sweep([fpt(s,k,z,-.012) for s,k in ik],rrect(.022,.007,0,0)),col=BLK,uv='semi')
# upper grille: chevron fins between two bright rails, own design
gk=[(-1,3),(-1,2),(-1,1),(1,0),(1,1),(1,2),(1,3)]
gb=[fpt(s,k,z6[k],-.002) for s,k in gk]; gt=[fpt(s,k,Z7[k]-.006,-.002) for s,k in gk]
bucket(gb+gt[::-1],.045,V3(0,-1,0))
for nm,r,z_ in (('b',gb,.007),('t',gt,-.007)): add('Body','Metal' if nm=='b' else 'Trim',*sweep([p+V3(0,.001,z_) for p in r],rrect(.012,.010,.003,1)),col=CHROME if nm=='b' else BLK,uv='box' if nm=='b' else 'semi',sharp=60)
xg=gb[-1][0]
for i in range(-9,10):
    x=i/9.6*xg; t=abs(x)/xg; c=t*CC[3]; tilt=.020*(1 if x>0 else -1 if x<0 else 0); zl,zh=lerp(.619,.608,t),lerp(.692,.700,t); p0,p1=F(c,zl)*V3(1 if x>=0 else -1,1,1),F(c,zh)*V3(1 if x>=0 else -1,1,1)
    p0=p0+V3(0,-.013,0); p1=p1+V3(tilt,-.013,0); h=.0042; V=[q+V3(dx,dy,0) for q in (p0,p1) for dx,dy in ((-h,-.02),(h,-.02),(h*.7,.006),(-h*.7,.006))]
    add('Body','Trim',V,[(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],out=tuple((p0+p1)/2),col=lin(66,68,72),uv='semi')
# front plate with holder
yp=F(0,.48)[1]+.010
add('Body','Trim',*box((0,yp-.004,.482),(.50,.016,.112),.004,1),col=BLK,uv='semi'); decal('Body','Trim',(0,yp+.0085,.482),(-1,0,0),(0,0,1),.47,.098,rect(0,0,512,120),t=.003)
# headlamps and fog lamps
def headlamp(s):
    lk=[3,4,5,6,7,8]; bot=[fpt(s,k,z6[k]+.001) for k in lk]+[S(y,z,s) for y,z in zip(TY,z6t)]; top=[fpt(s,k,Z7[k]-.004) for k in lk]+[S(y,Z7[9+i]-.004,s) for i,y in enumerate(TY)]
    inn=V3(-s*.35,-1,0); inn/=np.linalg.norm(inn)
    n=len(bot); lens=[[b,lerp(b,t,.5)+V3(s*.004,.005,0),t] for b,t in zip(bot,top)]
    bucket(bot+top[::-1],.075,inn,col=lin(44,45,48),shrink=.90,uv='semi')
    add('Body','Glass',*grid(lens),out=(0,.7,.6),ao=False).alpha=.42
    P=bot+top[::-1]; add('Body','Trim',*tube([p+inn*.003 for p in P],.0045,4,closed=True),col=SATIN,uv='semi')
    for k,r in ((4.0,.040),(6.2,.036)):
        i=int(k)-3; f=k-int(k); q=lerp(lerp(bot[i],top[i],.52),lerp(bot[i+1],top[i+1],.52),f); d=V3(s*.18,1,0); d/=np.linalg.norm(d); o=q+inn*.030
        V,Fc=lathe([(0,r),(-.004,r*.92),(-.022,r*.62),(-.030,r*.22),(-.012,r*.20),(-.006,.0002)],16,o,d); u=np.cross(V3(0,0,1),d); w_=np.cross(d,u)
        add('Body','LightFront',V,Fc,uvf=[[(.5+(V[j]-o)@u/r/2.1,.5+(V[j]-o)@w_/r/2.1) for j in q_] for q_ in Fc],out=tuple(o-d*.6),ao=False)
        add('Body','Metal',*lathe([(-.034,r*.98),(.003,r*1.13),(.005,r*1.05),(.001,r)],16,o,d),col=CHROME,ao=False)
    P=[lerp(b,t,.13)+inn*.018 for b,t in zip(bot[:7],top[:7])]; add('Body','LightFront',*sweep(P,rrect(.010,.008,0,0)),col=(1,1,1),ao=False)
    P=[lerp(b,t,.5)+inn*.012 for b,t in zip(bot[5:],top[5:])]; add('Body','Trim',*sweep(P[:4],rrect(.012,.017,.004,1)),col=AMBER,uv='gloss',ao=False)
    # fog lamp in a dark pocket
    q=fpt(s,6,.318); d=V3(s*.45,1,0); d/=np.linalg.norm(d)
    add('Body','Trim',*lathe([(-.02,.056),(.004,.056),(.007,.050),(-.004,.036),(-.010,.034)],16,q,d),col=BLK,uv='grain',sharp=40)
    V,Fc=lathe([(-.010,.0345),(-.003,.028),(.0,.0002)],12,q,d); u=np.cross(V3(0,0,1),d); w_=np.cross(d,u); add('Body','LightFront',V,Fc,uvf=[[(.5+(V[j]-q)@u/.075,.5+(V[j]-q)@w_/.075) for j in q_] for q_ in Fc],out=tuple(q-d),ao=False)
both(headlamp)
# ---------------------------------------------------------------- fender, doors, quarter
ND=9
def strip_out(pts): return pts
def fender(s):
    o=[(.662,z) for z in (.205,.27,.42,.56,.70,.735,.80,.86)]+[(.662,zs(.662)-.012),(.662,zs(.662))]+[(y,zs(y)) for y in (.80,.95,1.10,1.25,1.42)]+[(y,z-G) for y,z in zip(TY[1::-1],z6t[1::-1])]+[(SEAM-.004,z6[8]-G)]
    n=len(o); A=[(AF+AR*math.cos(a),ZA+AR*math.sin(a)) for a in np.linspace(pi-math.asin((.205-ZA)/AR),a40+.012,n)]
    paint(grid([[S(lerp(a[0],b[0],t),lerp(a[1],b[1],t),s) for a,b in zip(A,o)] for t in (0,.07,.24,.52,.80,.94,1)]))
both(fender)
ZD=[.262,.30,.42,.56,.66,.72,.74,.80]
def drows(y): h=zs(y); return ZD+[h-.050,h-.030,h-.012,h-.002]
def yr_(z): return max(AB+math.sqrt(max(0,.368**2-(z-ZA)**2)),-1.045)
CARD=('Trim',lin(120,112,98))
def fdoor(s): paint(grid([[S(y,z,s) for z in drows(y)] for y in (.655,.56,.42,.25,.08,-.10,-.21,-.278)]),inner=CARD)
def rdoor(s):
    R=[]
    for t in (0,.12,.32,.55,.78,1):
        row=[]
        for z in drows(lerp(-.285,-1.045,t)): row.append(S(lerp(-.285,yr_(z),t),z,s))
        R.append(row)
    paint(grid(R),inner=CARD)
both(fdoor); both(rdoor)
RRW=[.170,.205,.290,.400,.500,.545]; TL0,TL1=.652,.940; YQ=-1.600
def quarter(s):
    o=[(yr_(z)-.007,z) for z in (.262,.34,.42,.50,.56,.62,.70,.735,.80,.88)]+[(-1.052,zs(-1.05)-.014),(-1.052,zs(-1.05))]+[(y,zs(y)) for y in (-1.20,-1.34,-1.47,YQ)]+[(YQ,TL1),(YQ,.80),(YQ,TL0),(YQ,.56),(RSEAM-.004,.545+G)]
    n=len(o); A=[(AB+AR*math.cos(a),ZA+AR*math.sin(a)) for a in np.linspace(math.asin((.262-ZA)/AR),pi-a40-.012,n)]
    paint(grid([[S(lerp(a[0],b[0],t),lerp(a[1],b[1],t),s) for a,b in zip(A,o)] for t in (0,.07,.22,.45,.68,.86,.96,1)]),inner=CARD)
    paint(grid([[S(y,z,s,.0) for z in (.168,.200,.235,.256)] for y in (.875,.45,0,-.45,-.872)]),inner=('Trim',BLK)) # rocker
both(quarter)
# dark jamb behind every shut line, then black belt mouldings
def jamb(s):
    for y in (.6585,-.2815): add('Body','Trim',*sweep([S(y,z,s,-.0115) for z in (.21,.30,.42,.56,.72,.80,.88,zs(y)-.03,zs(y)-.008)],rrect(.004,.034,0,0),up=(0,1,0)),col=(.006,.006,.006),uv='mt',ao=False)
    add('Body','Trim',*sweep([S(yr_(z)-.0035,z,s,-.0115) for z in (.262,.34,.42,.50,.56,.62,.70,.80,.90,.96)],rrect(.004,.034,0,0),up=(0,1,0)),col=(.006,.006,.006),uv='mt',ao=False)
    add('Body','Trim',*sweep([S(y,.259,s,-.012) for y in (.70,.3,0,-.4,-.83)],rrect(.004,.03,0,0)),col=(.006,.006,.006),uv='mt',ao=False)
    add('Body','Trim',*sweep([V3(s*(Xe(y)-.016),y,zs(y)+.004) for y in (.60,.3,0,-.3,-.6,-.9,-1.2)],rrect(.030,.012,.004,1)),col=SATIN,uv='semi')
both(jamb)
# taxi strip on the doors (own graphics) + rub rail
def tstrip(s):
    def seg(ys,u0,u1):
        r=rect(0,376,512,64,0); G_=[]; UV=[]; zz=(.452,.540); zf=lambda y:.018*(.655-y)/1.7
        for i,y in enumerate(ys): G_.append([S(y,z+zf(y),s,.0022) for z in (zz[0],.497,zz[1])])
        V,Fc=grid(G_); f=lambda k:(r[0]+(r[2]-r[0])*((lerp(u0,u1,(ys[k//3]-ys[0])/(ys[-1]-ys[0])))),r[1]+(r[3]-r[1])*(k%3)/2)
        add('Body','Trim',V,Fc,uvf=[[f(k) for k in q] for q in Fc],out=(0,ys[len(ys)//2],.5))
    a=[.648,.42,.18,-.06,-.274]; b=[-.289,-.45,-.62,-.80]
    if s>0: seg(a,0.99,0.01); seg(b[:2]+[-.542],.99,.67); seg([-.5422,-.66,-.80],.99,.67)
    else: seg(a,.01,.99); seg(b[:2]+[-.542],.01,.33); seg([-.5422,-.66,-.80],.01,.33)
both(tstrip)
# ---------------------------------------------------------------- rear bumper, tailgate, tail lamps
rc=[1,.87,.73,.60,.44,.28,.14]; rall=[(-1,c) for c in rc]+[(1,0.)]+[(1,c) for c in rc[::-1]]
def bpt(s,c,z,off=0.): p=B(c,z)*V3(s,1,1); n=V3(p[0],p[1]+.9,0); n/=np.linalg.norm(n); return p+n*off
paint(merge(grid([[bpt(s,c,z) for z in RRW]+[bpt(s,c,.549,-.035)] for s,c in rall]),bside(1,False),bside(-1,False)))
lip(False)
CT=.60 # tailgate edge
def corner(s):
    # painted blocks under and over the lamp (part of the quarter visually)
    for z0,z1 in ((.549,TL0-.002),(TL1+.002,.990)):
        paint(grid([[bpt(s,c,z) for z in np.linspace(z0,z1,3)] for c in (CT+.012,.73,.87)]+[[S(YQ+.001,z,s) for z in np.linspace(z0,z1,3)]]))
    def L(z0,z1,mat,off,**k):
        P=[[bpt(s,c,z,o) for z,o in ((z0,-.004),(z0+.004,off),((z0+z1)/2,off+.004),(z1-.004,off),(z1,-.004))] for c in (CT+.016,CT+.022,.73,.87)]+[[S(YQ+.004,z,s,o) for z,o in ((z0,-.004),(z0+.004,off),((z0+z1)/2,off+.004),(z1-.004,off),(z1,-.004))]]
        P[0]=[bpt(s,CT+.014,p[2],-.004) for p in P[0]]; add('Body',mat,*grid(P),out=OUT,sharp=50,ao=False,**k)
    paint(grid([[bpt(s,c,z,-.006) for z in (TL0,TL1)] for c in (CT+.012,.73,.87)]+[[S(YQ,z,s,-.006) for z in (TL0,TL1)]]),mat='Trim',col=SATIN,uv='semi')
    L(TL0+.004,.762,'LightRear',.006,col=(1,1,1)); L(.766,.812,'Trim',.004,col=AMBER,uv='gloss'); L(.816,.850,'Trim',.004,col=(.78,.78,.76),uv='gloss'); L(.854,TL1-.004,'LightRear',.006,col=(1,1,1))
    p=bpt(s,.73,.36,.004); decal('Body','Trim',p,(s*-0+1,0*s,0),(0,0,1),.10,.026,rect(0,336,128,32),t=.006) if False else None
    add('Body','LightRear',*box(bpt(s,.62,.345,.003),(.13,.016,.030),.005,1,rotz(s*8)),col=(1,1,1),ao=False)
both(corner)
tc=[CT,.50,.38,.25,.12]; tall=[(-1,c) for c in tc]+[(1,0.)]+[(1,c) for c in tc[::-1]]
def tz(z): return z
paint(grid([[bpt(s,c,z,-.020 if .60<z<.74 and c<.40 else 0) for z in (.553,.585,.605,.735,.755,.80,.90,.965,.990)] for s,c in tall]),inner=CARD)
for s in (-1,1): add('Body','Trim',*sweep([bpt(s,CT+.006,z,-.0105) for z in (.55,.65,.75,.85,.985)],rrect(.004,.03,0,0),up=(1,0,0)),col=(.006,.006,.006),uv='mt',ao=False)
yq=bpt(1,0,.67,-.020)[1]
decal('Body','Trim',(0,yq-.008,.664),(1,0,0),(0,0,1),.47,.106,rect(0,0,512,120),t=.007)
add('Body','Metal',*box((0,bpt(1,0,.752)[1]-.004,.752),(.62,.020,.024),.007,1),col=CHROME)
# ---------------------------------------------------------------- greenhouse
zr=pchip([.10,-.2,-.55,-1.0,-1.33],[1.418,1.434,1.440,1.424,1.392]); Xr=pchip([.66,.05,-.5,-1.0,-1.6],[.57,.578,.592,.584,.562])
def Gx(y,z):
    h=(z-zs(y))/(zr(y)-zs(y)); return lerp(Xe(y)-.004,Xr(y),h)+.020*math.sin(pi*max(0,min(1,h)))
def g(y,z,s=1,off=0.): return V3(s*(Gx(y,z)+off),y,z+off*.25)
A0,A1=(.625,zs(.625)+.002),(.050,zr(.05)); C0,C1=(YQ,.992),(-1.330,zr(-1.33))
def aline(t): return (lerp(A0[0],A1[0],t),lerp(A0[1],A1[1],t)+.016*math.sin(pi*t))
def cline(t): return (lerp(C0[0],C1[0],t),lerp(C0[1],C1[1],t)+.012*math.sin(pi*t))
nb=8; nm_=5
outer=[(lerp(A0[0],C0[0],t),0) for t in np.linspace(0,1,nb+1)]; outer=[(y,zs(y)+.002 if i<nb else C0[1]) for i,(y,_) in enumerate(outer)]
outer+=[cline(t) for t in np.linspace(0,1,nm_+1)[1:]]+[(y,zr(y)) for y in np.linspace(C1[0],A1[0],nb+1)[1:]]+[aline(t) for t in np.linspace(1,0,nm_+1)[1:-1]]
dA=(.485,zs(.485)+.012); dA1=(.012,zr(0)-.038); dC=(-1.235,zs(-1.235)+.030); dC1=(-1.085,zr(-1.085)-.050)
def dl(p,q,n,bow=0.,ends=(0,0)):
    return [(lerp(p[0],q[0],t),lerp(p[1],q[1],t)+bow*math.sin(pi*t)) for t in np.linspace(0,1,n+1)]
bt=[(y,zs(y)+.012) for y in np.linspace(dA[0],-1.16,nb+1)]; bt[-1]=(-1.205,zs(-1.2)+.016)
rr=dl((-1.222,1.02),(-1.10,1.352),nm_-2); tp=[(y,zr(y)-.040) for y in np.linspace(-1.062,dA1[0],nb+1)]; aa=dl(dA1,dA,nm_,.012)[1:-1]
inner_=bt+[(-1.236,1.040),(-1.215,1.12),(-1.172,1.24),(-1.125,1.345)]+tp+aa
assert len(inner_)==len(outer),(len(inner_),len(outer))
def ghouse(s):
    R=[[g(*p,s) for p in outer],[g(lerp(a[0],b[0],.5),lerp(a[1],b[1],.5),s,.002) for a,b in zip(outer,inner_)],[g(*p,s) for p in inner_]]
    paint(grid(R,cv=True),solid=.016,inner=('Trim',LINER),sharp=45)
    # black window frame
    R=[[g(*p,s,o) for p in inner_] for o in (0,)]; c=np.mean([g(*p,s) for p in inner_],0)
    q=[g(*p,s,.0015) for p in inner_]; add('Body','Trim',*tube(q,1,4,closed=True,flat=(.004,.010),up=(1,0,.3)),col=SATIN,uv='semi')
    # glass: columns between bottom and top edge
    bot=[g(y,z,s,-.004) for y,z in bt+[(-1.236,1.040)]]; tt=tp[::-1]; col_t=[aa[-1],aa[-3] if len(aa)>3 else aa[1]]
    top=[g(*p,s,-.004) for p in [dA]+[aline_in(t) for t in ()]] if False else None
    ys=[.470,.36,.24,.12,.0,-.24,-.33,-.60,-.85,-1.06,-1.14,-1.20]; Gs=[]
    for y in ys:
        zt=min(zr(y)-.040, np.interp(-y,[-dA[0],-.36,-.24,-.12,-dA1[0]],[dA[1],dA[1]+.125,dA[1]+.245,dA[1]+.36,dA1[1]])) if y>0 else min(zr(y)-.040,np.interp(-y,[1.06,1.125,1.172,1.215,1.236],[1.385,1.345,1.24,1.12,1.04]))
        Gs.append([g(y,z,s,-.005) for z in (zs(y)+.008,(zs(y)+zt)/2,zt+.004)])
    add('Body','Glass',*grid(Gs),out=OUT,ao=False).alpha=1.
    # B pillar and rear quarter divider, window channels
    for y0,y1,lean in ((-.232,-.330,.0),(-.985,-1.010,.0)):
        P=[]
        for z0 in np.linspace(0,1,4):
            a=(lerp(zs(y0)+.004,zr(y0)-.036,z0)); P.append([g(y0,a,s,-.012),g(y0,a,s,.0),g(y0-.004,a,s,.002),g(y1+.004,a,s,.002),g(y1,a,s,.0),g(y1,a,s,-.012)])
        add('Body','Trim',*loft(P),col=SATIN,uv='semi')
    # mirror
    m=V3(s*.905,.500,1.020); R_=rotz(-s*10); O=[(math.copysign(abs(math.cos(a))**.72,math.cos(a))*.092,math.copysign(abs(math.sin(a))**.72,math.sin(a))*.060) for a in np.linspace(0,2*pi,14,endpoint=False)]
    V,Fc=loft([[R_@V3(x*k,y,z*k)+m for x,z in O] for y,k in ((.078,.45),(.066,.72),(.034,.93),(.0,1),(-.014,.985))]); add('Body','Paint',V,Fc,sharp=50)
    V,Fc=loft([[R_@V3(x*k,y,z*k)+m for x,z in O] for y,k in ((-.012,1.0),(-.022,.97),(-.022,.90))]); add('Body','Trim',V,Fc,col=BLK,uv='semi',sharp=40)
    V,Fc=loft([[R_@V3(x*.88,y,z*.86)+m for x,z in O] for y in (-.018,-.0235)]); add('Body','Metal',V,Fc,col=(.95,.96,.97),uv='mirror',ao=False)
    a=g(.47,.950,s,-.004); add('Body','Trim',*tube([a,a+V3(s*.045,.008,.010),m+V3(-s*.055,.02,-.040)],[.026,.018,.017],7),col=BLK,uv='semi')
    V=[g(.500,zs(.5)+.006,s,.004),g(.385,zs(.385)+.006,s,.004),g(.400,1.035,s,.004)]; V=V+[p-V3(s*.012,0,0) for p in V]; add('Body','Trim',V,[(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)],col=BLK,uv='semi')
    # door handles
    for y in (-.165,-.905):
        z=.806 if y>-.5 else .822; P=[S(y+t,z,s,o) for t,o in ((.080,-.004),(.070,.018),(.035,.026),(-.030,.026),(-.066,.018),(-.076,-.004))]
        add('Body','Paint',*sweep(P,rrect(.011,.024,.005,1)),sharp=60)
        V,Fc=lathe([(0,.036),(.0025,.034),(.0025,.0002)],12,S(y,z,s,.0),(s,0,0)); V=(V-S(y,z,s))*V3(1,1.45,.8)+S(y,z,s); add('Body','Trim',V,Fc,col=(.03,.03,.03),uv='semi')
both(ghouse)
# roof
zcr=pchip([0,.12,.3,.5,.75,.92,1],[1.452,1.476,1.496,1.500,1.490,1.468,1.450]); vv=[-1,-.965,-.88,-.72,-.5,-.25,0,.25,.5,.72,.88,.965,1]
def roofp(t,v):
    ye=lerp(A1[0],C1[0],t); y=lerp(lerp(.165,-1.432,t),ye,abs(v)**2.2); xe=Gx(ye,zr(ye)); z0=zr(ye); z=z0+(zcr(t)-z0)*(1-abs(v)**2.6)**.62; return V3(v*xe,y,z)
RT=[0,.06,.16,.30,.46,.62,.78,.92,1]
paint(grid([[roofp(t,v) for v in vv] for t in RT]),solid=.022,out=(0,-.6,.8),inner=('Trim',LINER))
for s in (-1,1):
    P=[g(*aline(t),s,.002) for t in (0,.35,.7,1)]+[g(y,zr(y),s,.002) for y in (-.25,-.55,-.85,-1.12,-1.33)]
    add('Body','Trim',*tube(P,1,5,flat=(.005,.008),up=(.5*s,0,1)),col=SATIN,uv='semi')
# windscreen + frit band
def wsp(v,h):
    t=(1-h); yb=lerp(.905,A0[0],abs(v)**2.2); zb=lerp(.952,A0[1],abs(v)**2.2); q=roofp(0,v); xb=Gx(*A0)*v; b=V3(xb,yb,zb); p=lerp(b,q,h); a=aline(h); p[1]+=.010*math.sin(pi*h)*(1-v*v); p[2]+=.012*math.sin(pi*h)*1.0
    if abs(v)==1: p=V3(v*Gx(*a),a[0],a[1])
    return p
vg=[-1,-.93,-.75,-.5,-.25,0,.25,.5,.75,.93,1]; hg=(.0,.25,.5,.75,1)
add('Body','Glass',*grid([[wsp(v,h) for h in hg] for v in vg]),out=(0,-.6,.9),ao=False).alpha=.42
P=[wsp(v,0) for v in vg]+[wsp(1,h) for h in hg[1:-1]]+[wsp(v,1) for v in vg[::-1]]+[wsp(-1,h) for h in hg[-2:0:-1]]
add('Body','Rubber',*tube(P,.0085,5,closed=True),col=RUB)
def band(h0,h1): add('Body','Trim',*grid([[wsp(v,h)+V3(0,-.004,-.003) for h in (h0,h1)] for v in vg]),solid=.002,out=(0,-.6,.9),col=(.01,.01,.01),uv='semi',ao=False)
band(0,.045); band(.955,1)
# cowl grille panel + wipers
add('Body','Trim',*grid([[hoodp(k,1,s)+V3(0,.004,-.010) if j==0 else (wsp(s*min(1,HU[k]),0)+V3(0,.004,-.006)) for j in (0,1)] for s,k in [(-1,k) for k in range(11,0,-1)]+[(1,k) for k in range(12)]]),solid=.008,out=(0,.6,0),col=BLK,uv='grain')
def wiper(v0,vt,h0,h1,L):
    b=wsp(v0,-.03)+V3(0,.010,.004); n=V3(0,.55,.83); m=wsp(vt,h0)+n*.026
    add('Body','Trim',*lathe([(-.02,.016),(.016,.016),(.022,.010)],8,b,n,cap=True),col=BLK,uv='semi'); add('Body','Trim',*tube([b+n*.012,lerp(b,m,.45)+n*.022,m],[.007,.0055,.004],5),col=BLK,uv='semi')
    P=[wsp(vt+(t-.5)*L*2,h0+(t-.5)*(h1))+n*.010 for t in np.linspace(0,1,6)]; add('Body','Rubber',*sweep(P,rrect(.007,.018,.002,1),up=n),col=RUB)
wiper(.72,.40,.100,.02,.42); wiper(-.10,-.42,.095,.02,.38)
# rear screen ring
def rsp(v,h):
    a=cline(h); xe=Gx(*a); yc=lerp(B(0,.99)[1],-1.440,h)-.012*math.sin(pi*h); y=lerp(yc,a[0],abs(v)**2.6); z=lerp(.992,lerp(1.452,a[1],abs(v)**2.6),h); 
    return V3(v*xe,y,z) if abs(v)<1 else V3(v*xe,a[0],a[1])
vo=[-1,-.8,-.5,0,.5,.8,1]; ho=[.33,.67]
ol=[(v,0) for v in vo]+[(1,h) for h in ho]+[(v,1) for v in vo[::-1]]+[(-1,h) for h in ho[::-1]]
il=[(v*.80 if abs(v)==1 else v*.86,.13) for v in vo]+[(.835,.36),(.830,.66)]+[(v*.80 if abs(v)==1 else v*.86,.845) for v in vo[::-1]]+[(-.830,.66),(-.835,.36)]
paint(grid([[rsp(*p) for p in ol],[rsp(lerp(a[0],b[0],.55),lerp(a[1],b[1],.55))+V3(0,-.003,.001) for a,b in zip(ol,il)],[rsp(*p) for p in il]],cv=True),solid=.018,out=(0,-.7,1.1),inner=('Trim',LINER))
add('Body','Rubber',*tube([rsp(*p)+V3(0,-.001,0) for p in il],1,4,closed=True,flat=(.004,.011),up=(0,-1,.6)),col=RUB)
add('Body','Glass',*grid([[rsp(v,h)+V3(0,.004,0) for h in (.115,.36,.61,.86)] for v in (-.84,-.66,-.33,0,.33,.66,.84)]),out=(0,-.7,1.1),ao=False).alpha=1.
b=rsp(0,.10); n=V3(0,-.75,.55); n/=np.linalg.norm(n); add('Body','Trim',*lathe([(-.01,.020),(.018,.020),(.024,.013)],9,b,n,cap=True),col=BLK,uv='semi')
add('Body','Trim',*tube([b+n*.016,rsp(-.20,.20)+n*.022,rsp(-.36,.22)+n*.014],[.007,.0055,.004],5),col=BLK,uv='semi'); add('Body','Rubber',*sweep([rsp(v,.215)+n*.008 for v in (-.62,-.45,-.28,-.12)],rrect(.007,.016,.002,1),up=n),col=RUB)
# roof spoiler with the high brake lamp, antenna
def sp(v,k): p=roofp(1,v); q=[V3(0,.050,.004),V3(0,-.045,-.004),V3(0,-.075,-.012),V3(0,-.076,-.024),V3(0,-.040,-.024),V3(0,.040,-.018)][k]; return p+q*V3(1,(1-.55*min(1,abs(v)/.84)**6),1-.5*min(1,abs(v)/.84)**6)
add('Body','Paint',*loft([[sp(v,k) for k in range(6)] for v in (-.84,-.78,-.55,0,.55,.78,.84)]),sharp=40)
add('Body','LightRear',*box(roofp(1,0)+V3(0,-.0765,-.018),(.22,.008,.011),.003,1),col=(1,1,1),ao=False)
a=roofp(.90,0); add('Body','Trim',*lathe([(-.006,.024),(.008,.020),(.018,.010),(.026,.006)],10,a,(0,-.15,1),cap=True),col=BLK,uv='semi'); add('Body','Trim',*tube([a+V3(0,-.003,.02),a+V3(0,-.10,.165)],[.0045,.0025],5),col=BLK,uv='semi')
# ---------------------------------------------------------------- underside, liners, exhaust, mudflaps
add('Body','Trim',*box((0,0,.185),(1.52,1.72,.03),.008,1),col=BLK,uv='matte')
for y0,y1 in ((.84,1.72),(-1.72,-.84)): add('Body','Trim',*box((0,(y0+y1)/2,.190),(.98,y1-y0,.03),.008,1),col=BLK,uv='matte')
def liner(s,cy):
    th=np.linspace(math.radians(-17),math.radians(197),13); R=AR+.004
    gA=[[V3(s*min(x,X(cy+R*math.cos(a),max(.18,ZA+R*math.sin(a)))-.018),cy+r*math.cos(a),ZA+r*math.sin(a)) for a in th] for x,r in ((9,R-.002),(.66,R+.004),(.50,R),(.49,R*.72),(.49,.02))]
    V,Fc=grid(gA); add('Body','Trim',V,Fc,solid=.004,out=lambda c:(s*.62-(c[0]-s*.62)*0+ (c[0]-s*.62)*2,cy+(c[1]-cy)*2.2,ZA+(c[2]-ZA)*2.2),col=(.018,.018,.018),uv='matte',ao=False)
    A=[S(cy+AR*math.cos(a),ZA+AR*math.sin(a),s,.0) for a in np.linspace(math.asin((.205-ZA)/AR),pi-math.asin((.205-ZA)/AR),15)]; add('Body','Trim',*tube(A,.0055,4),col=BLK,uv='grain')
    yb=cy-AR-.008; add('Body','Rubber',*grid([[V3(s*x,yb-.02*t,lerp(.235,.115,t)) for t in (0,.5,1)] for x in (.655,.72,.785)]),solid=.005,out=(s*.725,yb+1,.2),col=RUB)
    add('Body','Metal',*tube([V3(s*.40,cy,.27),V3(s*.62,cy,ZW)],.022,7),col=DARKM); add('Body','Metal',*lathe([(-.05,.028),(.0,.045),(.035,.045)],10,V3(s*.615,cy,ZW),(s,0,0),cap=True),col=DARKM)
    if cy>0: # caliper
        add('Body','Metal',*box((s*.665,cy-.105,ZW+.04),(.05,.06,.11),.012,1),col=(.25,.25,.25)); add('Body','Metal',*tube([V3(s*.58,cy-.01,.34),V3(s*.56,cy-.02,.60)],.030,7),col=DARKM)
for s in (-1,1):
    for cy in (AF,AB): liner(s,cy)
add('Body','Metal',*tube([V3(.42,-.9,.150),V3(.44,-1.5,.165),V3(.44,-1.77,.175)],.021,8),col=(.33,.31,.29)); add('Body','Metal',*box((.30,-1.52,.180),(.42,.20,.10),.03,2),col=(.33,.31,.29))
add('Body','Metal',*lathe([(-.05,.026),(.045,.027),(.045,.023),(-.03,.022)],12,V3(.44,-1.80,.176),(0,-1,-.03)),col=CHROME); add('Body','Trim',*lathe([(.0,.0225),(.0,.0002)],10,V3(.44,-1.80,.176),(0,-1,-.03)),col=(.005,.005,.005),uv='mt')
exec(open(os.path.join(HERE,'interior.py')).read())
exec(open(os.path.join(HERE,'finish.py')).read())
