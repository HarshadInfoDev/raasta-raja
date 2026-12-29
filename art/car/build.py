"""Bhopu - original small Indian hatchback, right-hand drive, no real maker's design.  Run: python3 art/car/build.py [-v]
Blender space: +Y front, +X right, Z up, origin on the ground at the wheelbase centre. Uses the mesh kit of the auto-rickshaw."""
import sys, os
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,os.path.join(HERE,'..','auto')); sys.path.insert(0,HERE)
from kit import *
import time
T0=time.time(); ROOT=os.path.dirname(os.path.dirname(HERE)); pi=math.pi; sg=lambda v,e: math.copysign(abs(v)**e,v)
# ---------------------------------------------------------------- colours (linear, multiply the material)
IVORY=lin(240,232,214); GOLD=lin(238,164,30); LINING=lin(176,168,150); BLK=lin(30,30,32); DGREY=lin(50,51,55); GREY=lin(112,113,114); BEIGE=lin(176,160,132)
SEATC=lin(158,120,84); PIPE=lin(226,210,176); AMBER=lin(255,132,8); STEEL=(.62,.62,.61); DARKM=(.20,.20,.20); CHROME=(.86,.86,.85); RUB=lin(36,35,35); MAT=lin(56,53,50)
def pchip(xs,ys):
    xs=np.array(xs,float); ys=np.array(ys,float)
    if xs[0]>xs[-1]: xs,ys=xs[::-1],ys[::-1]
    h=np.diff(xs); d=np.diff(ys)/h; m=np.zeros(len(xs)); m[0],m[-1]=d[0],d[-1]
    for i in range(1,len(xs)-1): m[i]=0 if d[i-1]*d[i]<=0 else 3*(h[i]+h[i-1])/((2*h[i]+h[i-1])/d[i-1]+(h[i]+2*h[i-1])/d[i])
    def f(x):
        x=min(max(x,xs[0]),xs[-1]); i=min(max(int(np.searchsorted(xs,x))-1,0),len(h)-1); t=(x-xs[i])/h[i]
        return ys[i]*(2*t**3-3*t*t+1)+h[i]*m[i]*(t**3-2*t*t+t)+ys[i+1]*(-2*t**3+3*t*t)+h[i]*m[i+1]*(t**3-t*t)
    return f
# ================================================================ BODY FORM: one plan outline whose size changes with height
WB,TR,WR=1.20,.725,.29; AR=.345; NF,NR=2.9,3.2          # half wheelbase, half track, wheel and arch radius, corner roundness
ins=pchip([.18,.26,.40,.55,.70,.80,.90,1.03],[.055,.030,.006,.0,.002,.010,.028,.062])
plan=pchip([-1.2,-.6,.3,.8,1.2],[.985,1,1,.995,.985])
yF=pchip([.18,.27,.38,.48,.545,.60,.70,.77],[1.800,1.856,1.880,1.884,1.872,1.858,1.842,1.812])
yR=pchip([.20,.30,.44,.54,.60,.75,.90,1.04],[-1.740,-1.788,-1.800,-1.792,-1.766,-1.752,-1.735,-1.706])
belt=pchip([-1.75,-1.2,-.5,.3,.80,1.2,1.55,1.80],[1.035,1.020,.985,.955,.932,.868,.806,.752])
def P(y,z,e=0.,flare=True):
    """half-width point at y; e = inset (negative: outwards)"""
    X=.821-ins(z)-e; q=0
    if flare:
        r=math.hypot(abs(y)-WB,z-WR); q=.007*math.exp(-((r-AR)/.035)**2)
    if y>WB: t=min(1,(y-WB)/(yF(z)-e-WB)); return V3((X*.985+q)*(1-t**NF)**(1/NF),y,z)
    if y<-WB: t=min(1,(-y-WB)/(-yR(z)-e-WB)); return V3((X*.985+q)*(1-t**NR)**(1/NR),y,z)
    return V3(X*plan(y)+q,y,z)
def FP(xf,z,e=0.): t=(1-abs(xf)**NF)**(1/NF); return V3((.821-ins(z)-e)*.985*xf,WB+t*(yF(z)-e-WB),z)
def RP(xf,z,e=0.): t=(1-abs(xf)**NR)**(1/NR); return V3((.821-ins(z)-e)*.985*xf,-WB+t*(yR(z)+e+WB),z)
mir=lambda p,s: V3(p[0]*s,p[1],p[2])
def ztop(y): return belt(y)
TOPE=lambda f: .028*sstep(.90,1.0,f)                       # the shoulder rolls over into bonnet and glass
def arch(y,c): d=AR*AR-(abs(y)-WB)**2; return WR+math.sqrt(d) if d>0 else 0
# ---------------------------------------------------------------- front: fender + bumper + nose as one skin
FZ=[.200,.235,.275,.345,.410,.460,.545,.620,.690,.738,.765]; FF=[(z-.2)/(.765-.2) for z in FZ]; FFT=1.
th=[8,20,34,50,68,90,112,130,146,160,172]
XF=[.905,.865,.81,.745,.66,.55,.43,.30,.15]
def fcol(k,f,e=0.):
    kind,v=k; ee=e+TOPE(f)
    if kind=='x':
        z=.2+f*(.765-.2)
        for _ in range(3): z=lerp(.2,ztop(FP(v,z)[1]),f)
        return FP(v,z,ee)
    y=v; zt=ztop(y); zb=.235 if y<1.2 else .2
    if kind=='a': y=WB+AR*math.cos(math.radians(v)); zt=ztop(y); zb=WR+AR*math.sin(math.radians(v))
    return P(y,lerp(zb,zt,f),ee)
right=[('y',.625),('y',.74),('y',WB-AR)]+[('a',a) for a in th[::-1]]+[('y',WB+AR)]+[('x',x) for x in XF]
cols=[(1,k) for k in right]+[(1,('x',0.))]+[(-1,k) for k in right[::-1]]
G=[[mir(fcol(k,f),s) for f in FF] for s,k in cols]; nR=len(right)
wid=lambda i: abs(i-nR)                                     # columns away from the centre line
xc=len(XF)
lipc=lambda i,j: j<2 and min(wid(i),wid(i+1))<xc
intake=lambda i,j: 2<=j<4 and max(wid(i),wid(i+1))<=5       # low, wide air opening
out_f=(0,.9,.55)
add('Body','Paint',*grid(G,skip=lambda i,j: lipc(i,j) or intake(i,j)),solid=.012,out=out_f,sharp=50,inner=('Trim',BLK))
add('Body','Trim',*grid(G,skip=lambda i,j: not lipc(i,j)),solid=.012,out=out_f,col=DGREY,uv='grain')
# air opening: dark box with three bars, frame
zz=(FZ[2],FZ[4]); xs=[XF[-i] for i in range(1,6)][::-1]; xs=[x for x in xs]+[0]+[-x for x in xs[::-1]]
add('Body','Trim',*grid([[FP(x,z,.05) for z in (zz[0]-.03,zz[1]+.03)] for x in xs]),solid=.01,out=(0,.9,.34),col=(.006,.006,.006),uv='matte')
for z in (.308,.343,.378): add('Body','Trim',*sweep([FP(x,z,.012) for x in xs],rrect(.020,.0085,.003,1)),col=BLK,uv='semi',sharp=60)
fr=[FP(x,zz[0],-.001) for x in xs]+[FP(xs[-1],.343,-.001)]+[FP(x,zz[1],-.001) for x in xs[::-1]]+[FP(xs[0],.343,-.001)]
add('Body','Trim',*tube(fr,.0085,5,closed=True),col=BLK,uv='semi')
# three slots in the nose, the family sign of the game's own vehicles
for k in range(3):
    z=.612+.030*k; w=.245-.030*k; q=np.linspace(-w,w,7)
    add('Body','Trim',*sweep([FP(x,z,.0005) for x in q],rrect(.006,.013,0,0)),col=(.004,.004,.004),uv='mt')
    add('Body','Paint',*sweep([FP(x,z+.0095,-.003) for x in q],rrect(.012,.006,.002,1)),sharp=60)
def blob(node,mat,S,xc_,zc,a,b,o0,dome,pw=.55,K=(0,.45,.8,1),n=20,uvs=None,**k):
    """rounded-square patch that follows a surface S(xf,z,inset), raised by o0 plus a dome"""
    V=[S(xc_,zc,-(o0+dome))]; L=[(0,0)]; F=[]
    for q in K[1:]:
        for i in range(n):
            t=2*pi*i/n; u,w=q*sg(math.cos(t),pw),q*sg(math.sin(t),pw); V.append(S(xc_+a*u,zc+b*w,-(o0+dome*(1-q**2.4)))); L.append((u,w))
    for i in range(n): F.append((0,1+i,1+(i+1)%n))
    for r in range(len(K)-2):
        for i in range(n): p=1+r*n; F.append((p+i,p+n+i,p+n+(i+1)%n,p+(i+1)%n))
    uvf=None if uvs is None else [[(.5+L[v][0]*.44*uvs[0],.5+L[v][1]*.44*uvs[1]) for v in f] for f in F]
    k.setdefault('sharp',60); return add(node,mat,V,F,uvf=uvf,out=lambda c:Vector((0,0,.6)),**k)
def rim(S,xc_,zc,a,b,o0,pw=.55,n=20): return [S(xc_+a*sg(math.cos(2*pi*i/n),pw),zc+b*sg(math.sin(2*pi*i/n),pw),-o0) for i in range(n)]
for s in (-1,1):
    S=lambda x,z,e,s=s: mir(FP(x,z,e),s)
    add('Body','Trim',*tube(rim(S,.715,.660,.158,.064,.001),.0115,6,closed=True),col=BLK,uv='semi')
    blob('Body','LightFront',S,.715,.660,.156,.062,.003,.013,uvs=(1,1),ao=False)
    blob('Body','Trim',S,.845,.565,.070,.016,.002,.007,K=(0,.7,1),n=14,col=AMBER,uv='gloss',ao=False)
    add('Body','Trim',*tube(rim(S,.845,.565,.071,.017,.000,n=14),.0045,4,closed=True),col=BLK,uv='mt')
    # bumper corner pad
    add('Body','Rubber',*sweep([S(x,.475,-.002) for x in (.60,.72,.82,.90,.945)],rrect(.014,.030,.005,1)),col=RUB,sharp=60)
def line(pts,w=.0055,node='Body',d=.004): add(node,'Trim',*sweep(pts,[(-w/2,-d),(w/2,-d),(w/2,.0004),(-w/2,.0004)],up=(1,0,0)),col=(.004,.004,.004),uv='mt',ao=False,wear=0,sharp=60)
def groove(Q,node='Body',w=.0032): add(node,'Trim',*tube(Q,w,4),col=(.004,.004,.004),uv='mt',ao=False,sharp=80)
qx=XF+[0]; groove([FP(x,.545,.0015) for x in qx]+[FP(-x,.545,.0015) for x in qx[-2::-1]])
for s in (-1,1): groove([mir(P(y,lerp(.40,.545,t),.0015),s) for y,t in ((1.545,.0),(1.546,.5))]+[mir(FP(.90,.545,.0015),s)])
# front plate
add('Body','Trim',*box((0,yF(.475)+.001,.480),(.42,.022,.105),.006,1),col=BLK,uv='semi')
decal('Body','Trim',V3(0,yF(.475)+.0155,.480),(-1,0,0),(0,.0,1),.385,.090,rect(0,0,512,120),t=.005)
# ---------------------------------------------------------------- bonnet, cowl
def wsb(p): return V3(.735*p,.935-.150*abs(p)**2.2,.968-.030*abs(p)**2)       # windscreen foot
def wst(p): return V3(.590*p,.375-.085*abs(p)**2.2,1.412-.020*abs(p)**2.4)      # and head
crown=pchip([.78,1.2,1.55,1.75,1.82],[.022,.044,.040,.018,.0])
TT=[-1,-.9,-.7,-.45,0,.45,.7,.9,1]; stB=[('y',.79),('y',.876),('y',.978),('a',112),('a',90),('a',68),('a',50),('a',34),('y',WB+AR)]+[('x',x) for x in XF]
rows=[]
for k in stB:
    e=fcol(k,1.); bow=max(0,(1.10-e[1])/.31)*.150; rows.append([V3(e[0]*t,e[1]+bow*(1-abs(t)**2.2),e[2]+crown(e[1])*(1-abs(t)**2.4)) for t in TT])
rows.insert(0,[p+V3(0,-.010,-.028) for p in rows[0]]); e=fcol(('x',0.),1.); add('Body','Paint',*merge(grid(rows),([rows[-1][i] for i in range(9)]+[e],[(i,i+1,9) for i in range(8)])),solid=.010,out=(0,1.1,.4),sharp=50,weld=3e-4)
for s in (-1,1): groove([mir(fcol(k,1.,.001)+V3(0,0,-.004),s) for k in right[1:]]+([V3(0,e[1],e[2]-.004)] if s>0 else []))
qp=[-.965,-.85,-.6,-.3,0,.3,.6,.85,.965]
add('Body','Trim',*grid([[wsb(p)+V3(0,.055*(1-.5*abs(p)),-.020),wsb(p)+V3(0,.028,.004),wsb(p)+V3(0,-.012,.006),wsb(p)+V3(0,-.030,-.030)] for p in qp]),solid=.006,out=(0,.8,.5),col=BLK,uv='mt')
for x0,x1,z1 in ((.10,.60,.022),(-.42,.08,.022)): # wipers, parked
    n_=V3(0,.63,.78); a=wsb(x0/.735)+V3(0,.012,.016); g=lambda p,t: lerp(wsb(p),wst(p),t)+n_*.012
    b=g(x1/.735,.075); add('Body','Metal',*tube([a,a+V3(0,.004,.012),b],.0045,5),col=DARKM); add('Body','Rubber',*sweep([g(lerp(x0-.06,x1+.10,t)/.735,.045+.045*t) for t in np.linspace(0,1,5)],rrect(.012,.008,.002,1),up=(0,1,.5)),col=RUB)
    add('Body','Metal',*lathe([(0,.013),(.014,.013),(.018,.009)],8,a-V3(0,0,.012),(0,.4,1),cap=True),col=DARKM)
# ---------------------------------------------------------------- side: rocker, doors, quarter, rear end
RZ=[.235,.275,.330,.420,.485,.545,.640,.760,.880,.960,1.010,1.035]; RF=[(z-.235)/.8 for z in RZ]
XR=[.885,.84,.78,.70,.60,.48,.33,.17]; DB=-.285; DR=-1.048; DF=.620; DZ=.305
def rcol(k,f,e=0.):
    kind,v=k; ee=e+TOPE(f)
    if kind=='x':
        z=lerp(.235,1.035,f)
        for _ in range(3): z=lerp(.235,ztop(RP(v,z)[1]),f)
        return RP(v,z,ee)
    y=v; zb=.235
    if kind=='a': y=-WB+AR*math.cos(math.radians(v)); zb=WR+AR*math.sin(math.radians(v))
    if kind=='d': zb=arch(y,-1)
    return P(y,lerp(zb,ztop(y),f),ee)
tq=[74,90,108,124,140,155,170]
rq=[('d',DR-.004)]+[('a',a) for a in tq]+[('y',-WB-AR)]+[('x',x) for x in XR]
rcols=[(1,k) for k in rq]+[(1,('x',0.))]+[(-1,k) for k in rq[::-1]]; nq=len(rq); wq=lambda i: abs(i-nq); xq=len(XR)
G=[[mir(rcol(k,f),s) for f in RF] for s,k in rcols]
low=lambda i,j: j<5 and min(wq(i),wq(i+1))<xq and j<2
add('Body','Paint',*grid(G,skip=low),solid=.012,out=(0,-.9,.6),sharp=50,inner=('Trim',BLK)); add('Body','Trim',*grid(G,skip=lambda i,j: not low(i,j)),solid=.012,out=(0,-.9,.6),col=DGREY,uv='grain')
qx=XR+[0]; groove([RP(x,.545,.0012) for x in qx]+[RP(-x,.545,.0012) for x in qx[-2::-1]])
hx=.800; HL=[RP(hx,z,.0015) for z in (.99,.90,.78,.66,.585)]+[RP(x,.575,.0015) for x in (.76,.5,.25,0)]; groove(HL+[mir(p,-1) for p in HL[-2::-1]])
for s in (-1,1):
    # rocker with a black guard
    add('Body','Paint',*grid([[mir(P(y,z),s) for z in (.235,.268,DZ-.003)] for y in (.630,.40,.1,-.2,-.5,-.75,-.856)]),solid=.012,out=(0,0,.27))
    add('Body','Trim',*sweep([mir(P(y,.262,-.004),s) for y in (.845,.5,.1,-.3,-.65,-.850)],rrect(.022,.052,.008,1)),col=DGREY,uv='grain',sharp=60)
    for c in (WB,-WB): # arch edge and wheel house
        A=[(c+AR*math.cos(math.radians(a)),WR+AR*math.sin(math.radians(a))) for a in np.linspace(-6,186,17)]
        add('Body','Trim',*tube([mir(P(y,max(z,.235),.0095),s) for y,z in A],.0095,5),col=DGREY,uv='semi')
        x1=.44 if c>0 else .56
        add('Body','Trim',*grid([[V3(s*x,c+(y-c)*1.03,WR+(z-WR)*1.03) for y,z in A[::2]] for x in (.792,x1)]),solid=.006,out=lambda q,c=c:Vector((q[0],c,.25)),col=BLK,uv='matte')
        V=[V3(s*x1,c,.40)]+[V3(s*x1,c+(y-c)*1.04,WR+(z-WR)*1.04) for y,z in A[::2]]; add('Body','Trim',V,[(0,i,i+1) for i in range(1,len(V)-1)],solid=.006,out=(s*.8,c,.4),col=BLK,uv='matte')
def band(y): return ztop(y)-.105                            # gold line under the shoulder
def goldline(ys,s,node): add(node,'Trim',*sweep([mir(P(y,band(y),-.0015),s) for y in ys],rrect(.005,.017,.002,1)),col=GOLD,uv='semi',sharp=60)
for s in (-1,1): goldline((1.42,1.30,1.1,.9,.75,.632),s,'Body'); goldline((-1.062,-1.2,-1.35,-1.48,-1.58,-1.65),s,'Body')
# ---- doors. Everything of the rear left one hangs on its own node with the hinge at its front edge
ACard=.062
def door(s,y0,y1,node,win):
    """y0 front edge, y1 rear edge, win: (belt front, belt rear, top front, top rear) of the glass"""
    ys=[lerp(y0,y1,t) for t in (0,.03,.28,.55,.80,.97,1)] if y1>-.8 else [y0,y0-.02,-.50,-.70,-.850]+[-WB+AR*math.cos(math.radians(a)) for a in (20,34,48,57)]+[y1]
    zb=lambda y: max(DZ,arch(y,-1)+.010) if y<-.5 else DZ
    fr_=[0,.04,.22,.42,.60,.76,.90,.97,1]; e=lambda f: TOPE(f)
    O=[[mir(P(y,lerp(zb(y),ztop(y),f),e(f)),s) for f in fr_] for y in ys]
    I=[[mir(P(y,lerp(zb(y),ztop(y),f),ACard,False),s) for f in fr_] for y in ys]; J=len(fr_); n=len(ys)
    V,F=merge(grid(O)); ring=[(i,0) for i in range(n)]+[(n-1,j) for j in range(1,J)]+[(i,J-1) for i in range(n-2,-1,-1)]+[(0,j) for j in range(J-2,0,-1)]; m=len(ring); o=len(V)
    V=np.vstack([V,[I[i][j] for i,j in ring]]); F=list(F)+[(ring[q][0]*J+ring[q][1],ring[(q+1)%m][0]*J+ring[(q+1)%m][1],o+(q+1)%m,o+q) for q in range(m)]
    add(node,'Paint',V,F,out=lambda c,s=s: Vector((s*.79,(y0+y1)/2,.66)),sharp=40)
    add(node,'Trim',*grid(I),solid=.006,out=(s*1.6,(y0+y1)/2,.6),col=BEIGE,uv='grain')
    ym=(y0+y1)/2; cx=lambda y,z,d: mir(P(y,z,ACard+d,False),s)
    add(node,'Trim',*sweep([cx(y,.70,.018) for y in (y0-.09,ym,max(y1,-.98)+.09)],rrect(.045,.036,.012,1)),col=DGREY,uv='grain')            # arm rest
    add(node,'Trim',*sweep([cx(y,.41,.010) for y in (y0-.10,ym,max(y1,-.80)+.06)],rrect(.030,.10,.010,1)),col=DGREY,uv='grain')              # pocket
    p=cx(y0-.14,.80,.012); add(node,'Metal',*box(p,(.012,.085,.020),.004,1),col=CHROME)
    # outside handle, near the rear edge
    yh=y1+.13 if y1>-.8 else y1+.12; zh=ztop(yh)-.155; a=mir(P(yh+.05,zh,-.011),s); b=mir(P(yh-.05,zh,-.011),s)
    add(node,'Trim',*box(mir(P(yh,zh,.002),s),(.008,.120,.036),.003,1),col=(.01,.01,.01),uv='mt'); add(node,'Trim',*sweep([mir(P(yh+.062,zh+.002,.0),s),a,b,mir(P(yh-.062,zh+.002,.0),s)],rrect(.012,.017,.005,1)),col=BLK,uv='semi')
    goldline([y for y in np.linspace(y0-.008,y1+.008,5)],s,node)
    # window: belt strip, frame, glass
    W=[win(t,w) for w in (0,) for t in (0,.33,.67,1)]+[win(1,.33),win(1,.67)]+[win(t,1) for t in (1,.67,.33,0)]+[win(0,.67),win(0,.33)]
    add(node,'Trim',*tube([mir(p,s) for p in W],1,4,closed=True,flat=(.010,.019),up=(1,0,.35)),col=BLK,uv='semi',sharp=60)
    add(node,'Glass',*grid([[mir(win(t,w)-V3(.002,0,0),s) for w in (0,.5,1)] for t in (0,.33,.67,1)]),out=(0,ym,1.1),ao=False)
# ---------------------------------------------------------------- upper body: pillars, rails, glass openings
rail=pchip([.30,.0,-.4,-.85,-1.15,-1.38],[1.385,1.418,1.432,1.428,1.408,1.372]); railx=pchip([.30,-.2,-.85,-1.38],[.590,.612,.610,.566])
def SU(yb,yt,w,e=0.):
    """side surface over the belt line: w 0 belt .. 1 rail, slightly barrelled"""
    a=P(yb,ztop(yb),.028+e,False); b=V3(railx(yt)-e,yt,rail(yt)); q=lerp(a,b,w); q[0]+=.020*math.sin(pi*w); return q
KY=[(.79,.30),(.705,.225),(.40,.06),(.08,-.09),(-.238,-.238),(-.330,-.330),(-.56,-.55),(-.80,-.78),(-1.035,-.985),(-1.23,-1.12),(-1.40,-1.25),(-1.525,-1.36)]
WR_=[0,.07,.5,.93,1]
for s in (-1,1):
    hole=lambda i,j: (1<=i<4 or 5<=i<8) and j<3
    G=[[mir(SU(a,b,w),s) for w in WR_] for a,b in KY]
    add('Body','Paint',*grid(G,skip=lambda i,j: hole(i,j) or i==4),solid=.024,out=(0,-.3,1.1),sharp=50,inner=('Trim',LINING))
    add('Body','Trim',*grid(G,skip=lambda i,j: i!=4),solid=.030,out=(0,-.3,1.1),col=BLK,uv='semi',inner=('Trim',LINING))
    fw=lambda t,w: SU(lerp(.690,-.226,t),lerp(.212,-.226,t),lerp(.020,.925,w),.003); rw=lambda t,w: SU(lerp(-.342,-1.022,t),lerp(-.342,-.972,t),lerp(.020,.925,w),.003)
    door(s,DF,DB+.004,'Body',fw); door(s,DB-.004,DR,'DoorRL' if s<0 else 'Body',rw)
    groove([mir(P(DF+.003,z,.002),s) for z in (.24,.45,.65,.80,.93)]); groove([mir(P(DB,z,.002),s) for z in (.31,.45,.65,.85,.96)])
    # roof gutter
    add('Body','Rubber',*tube([mir(V3(railx(y)-.004,y,rail(y)+.004),s) for y in (.300,.15,0,-.2,-.5,-.8,-1.05,-1.22,-1.36)],.0085,5),col=RUB)
    # mirrors, tucked inside the body width
    m=V3(s*.768,.600,1.030); R=rotz(-s*8); O=[(sg(math.cos(a),.6)*.054,sg(math.sin(a),.6)*.050) for a in np.linspace(0,2*pi,14,endpoint=False)]
    add('Body','Trim',*loft([[R@V3(x*k,y,z*k)+m for x,z in O] for y,k in ((.060,.35),(.052,.70),(.030,.95),(.0,1),(-.012,.95))]),col=IVORY,uv='gloss',sharp=50)
    add('Body','Metal',*loft([[R@V3(x*.88,y,z*.86)+m for x,z in O] for y in (-.008,-.0138)]),col=(.95,.96,.97),uv='mirror',ao=False)
    add('Body','Trim',*tube([V3(s*.715,.635,.965),V3(s*.735,.620,.985),V3(s*.752,.612,1.005)],.015,6),col=BLK,uv='semi')
# ---------------------------------------------------------------- roof (ivory, stays ivory when the body is repainted)
zc=pchip([.375,.15,-.42,-.92,-1.36,-1.46],[1.412,1.455,1.495,1.480,1.428,1.410]); RT=[-1,-.985,-.92,-.80,-.6,-.3,0,.3,.6,.80,.92,.985,1]
def roof(y,t):
    yy=y+(.085*(1-abs(t)**2.2) if y>.29 else 0)*sstep(.05,.30,y)-(.050*(1-abs(t)**3) if y<-1.32 else 0)
    zr=rail(y)+.002; return V3((railx(y)-.004)*t,yy,zr+(zc(yy)-zr)*(1-abs(t)**2.8)**(1/2.0))
RY=[.300,.17,.0,-.2,-.42,-.70,-.95,-1.18,-1.36]
add('Body','Trim',*grid([[roof(y,t) for t in RT] for y in RY]),solid=.010,out=(0,-.5,1.1),col=IVORY,uv='gloss',sharp=50)
add('Body','Trim',*grid([[roof(y,t)*V3(.985,1,1)-V3(0,0,.024) for t in RT] for y in RY]),solid=.004,out=(0,-.5,3),col=LINING,uv='grain',sharp=50)     # headliner
for q in (-.36,.36): add('Body','Trim',*sweep([roof(y,q)+V3(0,0,.001) for y in (.17,.0,-.2,-.42,-.70,-.95,-1.16)],rrect(.022,.010,.003,1)),col=IVORY,uv='gloss')
# spoiler lip with the high brake lamp, aerial
add('Body','Trim',*loft([[roof(-1.36,t)+V3(0,.02,.006),roof(-1.36,t)+V3(0,-.075+.02*abs(t),.000),roof(-1.36,t)+V3(0,-.072+.02*abs(t),-.016),roof(-1.36,t)+V3(0,.01,-.010)] for t in (-.93,-.8,-.5,0,.5,.8,.93)]),col=IVORY,uv='gloss')
add('Body','LightRear',*box((0,-1.476,1.418),(.22,.030,.012),.004,1),ao=False)
add('Body','Rubber',*tube([V3(0,-1.17,1.45),V3(0,-1.185,1.474),V3(0,-1.31,1.495)],[.010,.006,.003],5),col=RUB,tag='thin')
# ---------------------------------------------------------------- windscreen
WP=[-1,-.93,-.72,-.4,0,.4,.72,.93,1]; ws0=lambda p,t: lerp(wsb(p),wst(p),t)+V3(0,.5,.6)*(.030*math.sin(pi*t)*(1-.6*abs(p)))
def hug(f,yb,yt):
    return lambda p,t: f(p,t)+(mir(SU(yb,yt,t),1 if p>0 else -1)-f(math.copysign(1,p),t))*abs(p)**5
ws=hug(ws0,.79,.30)
add('Body','Paint',*grid([[ws(p,t) for t in (.955,1.0,1.03)] for p in WP]),solid=.016,out=(0,-.3,1.0),inner=('Trim',LINING))
add('Body','Trim',*grid([[ws(p,t) for t in (-.01,.06,.35,.65,.905,.965)] for p in WP],skip=lambda i,j: 0<i<7 and 0<j<4),solid=.006,out=(0,-.3,1.0),col=(.006,.006,.007),uv='gloss')
add('Body','Glass',*grid([[ws(p,t)-V3(0,.003,.003) for t in (.05,.35,.65,.91)] for p in WP[1:-1]]),out=(0,-.3,1.0),ao=False)
# ---------------------------------------------------------------- tailgate glass
def tg0(p,t):
    b=RP(.90*abs(p),1.035,.028)*V3(math.copysign(1,p),1,1); u=V3(.566*p,-1.432+.072*abs(p)**2.4,1.404-.032*abs(p)**2.4); return lerp(b,u,t)+V3(0,-.5,.4)*(.030*math.sin(pi*t)*(1-abs(p)**3))
tg=hug(tg0,-1.525,-1.36)
TP=[-1,-.86,-.6,-.3,0,.3,.6,.86,1]
add('Body','Paint',*grid([[tg(p,t) for t in (-.02,.13,.5,.88,1.02)] for p in TP],skip=lambda i,j: 0<i<7 and 0<j<3),solid=.022,out=(0,-1.0,1.1),inner=('Trim',LINING),sharp=50)
add('Body','Glass',*grid([[tg(p*.86,lerp(.12,.89,t))+V3(0,.004,0) for t in (0,.5,1)] for p in (-1,-.6,-.2,.2,.6,1)]),out=(0,-1.0,1.1),ao=False)
fr=[tg(p*.86,.12) for p in (-1,-.5,0,.5,1)]+[tg(.86,.5)]+[tg(p*.86,.89) for p in (1,.5,0,-.5,-1)]+[tg(-.86,.5)]
add('Body','Rubber',*tube([p+V3(0,-.002,0) for p in fr],1,4,closed=True,flat=(.006,.013),up=(0,1,.2)),col=RUB)
a=tg(0,.05)+V3(0,-.016,0); add('Body','Metal',*lathe([(-.02,.016),(.012,.016),(.018,.010)],8,a,(0,-1,.2),cap=True),col=DARKM); add('Body','Metal',*tube([a+V3(0,-.012,0),tg(.30,.17)+V3(0,-.018,0)],.005,5),col=DARKM); add('Body','Rubber',*sweep([tg(p,.145+.045*p)+V3(0,-.012,0) for p in (.02,.25,.48)],rrect(.012,.008,.002,1),up=(0,-1,.2)),col=RUB)
# ---------------------------------------------------------------- rear lamps, plate, handle, reflectors
for s in (-1,1):
    S=lambda x,z,e,s=s: mir(RP(x,z,e),s)
    k=dict(n=16,K=(0,.75,1),ao=False); blob('Body','Trim',S,.905,.800,.066,.136,.0015,.002,n=18,K=(0,.8,1),col=BLK,uv='semi')
    add('Body','Trim',*tube(rim(S,.905,.800,.066,.136,.001,n=18),.0070,5,closed=True),col=BLK,uv='semi')
    blob('Body','LightRear',S,.905,.868,.056,.056,.005,.010,**k); blob('Body','Trim',S,.905,.776,.056,.026,.005,.008,col=AMBER,uv='gloss',**k); blob('Body','Trim',S,.905,.712,.056,.028,.005,.008,col=(.78,.78,.76),uv='gloss',**k)
    decal('Body','Trim',RP(.52*s,.470,-.004),(1,0,0),(0,0,1),.15,.026,rect(136,260,256,32),t=.004)
    add('Body','Rubber',*sweep([S(x,.475,-.002) for x in (.72,.82,.90,.955,.985)],rrect(.014,.030,.005,1)),col=RUB,sharp=60)
add('Body','Trim',*box((0,yR(.80)-.002,.795),(.56,.014,.150),.010,1),col=BLK,uv='semi'); decal('Body','Trim',V3(0,yR(.79)-.013,.785),(1,0,0),(0,0,1),.42,.098,rect(0,0,512,120),t=.005)
add('Body','Metal',*sweep([V3(x,yR(.90)-.012,.893) for x in (-.30,0,.30)],rrect(.022,.022,.006,1)),col=CHROME)
# ================================================================ FLOOR, FIREWALL, UNDERSIDE
FL=.270
add('Body','Trim',*box((0,-.27,FL-.030),(1.500,1.95,.060),.0,1),col=DGREY,uv='grain'); add('Body','Trim',*box((0,-.55,.200),(1.10,2.05,.07),.01,1),col=BLK,uv='matte')
add('Body','Trim',*grid([[V3(x,y,z) for y,z in ((.60,FL+.002),(.72,FL+.045),(.80,.42),(.83,.62),(.86,.95))] for x in (-.76,-.45,0,.45,.76)]),solid=.012,out=(0,1.8,.5),col=DGREY,uv='grain')
add('Body','Trim',*box((0,1.30,.215),(.86,1.00,.030),.01,1),col=BLK,uv='matte')
for s in (-1,1): add('Body','Trim',*sweep([V3(s*.735,y,.295) for y in (.72,.3,-.3,-.80)],rrect(.085,.075,.012,1)),col=DGREY,uv='semi')
def mat_(x0,x1,y0,y1): add('Body','Rubber',*box(((x0+x1)/2,(y0+y1)/2,FL+.004),(x1-x0,y1-y0,.010),.004,1),col=MAT)
for s in (-1,1): mat_(*sorted((s*.12,s*.66)),.12,.58); mat_(*sorted((s*.12,s*.66)),-.66,-.34)
add('Body','Trim',*sweep([V3(0,y,z) for y,z in ((.70,.40),(.40,.36),(.10,.365),(-.40,.355))],rrect(.150,.15,.03,1)),col=DGREY,uv='grain')
add('Body','Trim',*box((0,.24,.440),(.115,.17,.02),.008,1),col=BLK,uv='semi'); add('Body','Rubber',*lathe([(0,.040),(.02,.036),(.045,.018),(.055,.010)],10,(0,.255,.445),(0,-.1,1)),col=RUB); add('Body','Metal',*tube([V3(0,.255,.48),V3(0,.235,.60)],.007,6),col=CHROME); add('Body','Trim',*lathe([(-.03,.010),(-.015,.020),(.012,.024),(.028,.017),(.034,.0002)],10,(0,.231,.620),(0,-.16,1)),col=BLK,uv='semi')
add('Body','Trim',*sweep([V3(.045,-.02,.432),V3(.045,-.14,.455),V3(.045,-.25,.478)],rrect(.026,.026,.009,1)),col=BLK,uv='semi')
# exhaust, rear axle beam, tank
add('Body','Metal',*lathe([(-.19,.0002),(-.19,.05),(-.17,.065),(.17,.065),(.19,.05),(.19,.0002)],12,(.18,-1.52,.265),(1,0,0)),col=(.33,.31,.29)); add('Body','Metal',*tube([V3(.42,-1.52,.262),V3(.50,-1.60,.255),V3(.50,-1.80,.245)],.020,8),col=CHROME)
add('Body','Metal',*tube([V3(-.62,-1.2,.27),V3(.62,-1.2,.27)],.028,8),col=DARKM)
# ================================================================ SEATS
def seat(x,y,zt,w,hd=True):
    """zt: top of the cushion"""
    pad('Body',w,.49,.115,4,(x,y+.055,zt-.113),rows=3,cols=2,col=SEATC,pipe=PIPE,groove=.010,puff=.008); R=rotz(180)@rotx(70); o=(x,y-.190,zt-.045)
    c0=V3(*o); V,F=grid([[c0+R@V3(q*w*.96/2,v*.60,-.012-.040*(1-abs(q)**4)) for v in (-.02,.12,.5,.88,.98)] for q in (-1,-.9,-.5,0,.5,.9,1)]); add('Body','Trim',V,F,solid=.012,out=c0+R@V3(0,.3,.10),col=DGREY,uv='grain') if hd else None
    pad('Body',w*.98,.60,.095,4,c0+R@V3(0,.30,-.014),rot=R,rows=3,cols=2,col=SEATC,pipe=PIPE,groove=.010,puff=.010,cross=[.72])
    if hd:
        add('Body','Trim',*box((x,y+.02,FL+.085),(w*.82,.40,.16),.02,1),col=BLK,uv='matte'); t=R@V3(0,1,0)
        for q in (-.055,.055): add('Body','Metal',*tube([c0+R@V3(q,.58,.03),c0+R@V3(q,.665,.03)],.006,5),col=CHROME)
        pad('Body',.245,.150,.085,1,c0+R@V3(0,.735,-.012),rot=R,rows=2,cols=4,edge=.055,col=SEATC,pipe=PIPE)
DS=V3(.360,-.100,.500); PS=V3(-.360,-.850,.500)
seat(DS[0],DS[1],DS[2],.50); seat(-.360,DS[1]+.130,DS[2],.50)
add('Body','Trim',*box((0,PS[1]+.03,.325),(1.30,.46,.115),.01,1),col=DGREY,uv='grain')
pad('Body',1.30,.50,.120,6,(0,PS[1]+.045,PS[2]-.118),rows=3,cols=2,col=SEATC,pipe=PIPE,groove=.010,puff=.008)
R=rotz(180)@rotx(70); c0=V3(0,PS[1]-.190,PS[2]-.045); pad('Body',1.26,.60,.095,6,c0+R@V3(0,.30,-.014),rot=R,rows=3,cols=2,col=SEATC,pipe=PIPE,groove=.010,puff=.010,cross=[.72])
add('Body','Trim',*grid([[c0+R@V3(q*.64,v,-.016) for v in (-.14,.3,.60)] for q in (-1,0,1)]),solid=.010,out=c0+R@V3(0,.3,.10),col=BLK,uv='matte')
for x in (-.36,.36): pad('Body',.245,.150,.080,1,c0+R@V3(-x,.690,-.012),rot=R,rows=2,cols=4,edge=.055,col=SEATC,pipe=PIPE)
add('Body','Trim',*grid([[V3(x*k,y,.965+.02*(y<-1.5)) for x in (-1,-.5,0,.5,1)] for y,k in ((-1.24,.70),(-1.42,.67),(-1.58,.54))]),solid=.012,out=(0,-1.4,.5),col=DGREY,uv='grain')     # parcel shelf
# ================================================================ DASHBOARD
def dy(x): return lerp(wsb(min(1,abs(x)/.735)),wst(min(1,abs(x)/.735)),.02)[1]
D=[]
for x in (-.725,-.71,-.6,-.35,-.1,0,.1,.35,.6,.71,.725):
    k=.985 if abs(x)>.715 else 1; f=.02*(abs(x)/.72)**4; D.append([V3(x,y,z*k+(1-k)*.8) for y,z in ((dy(x)-.045,.940),(.66,.955),(.575-f,.948),(.545-f,.925),(.540-f,.880))])
add('Body','Trim',*grid(D),solid=.010,out=(0,.8,.7),col=DGREY,uv='grain',sharp=60)
D2=[[V3(x,y-.02*(abs(x)/.72)**4,z) for y,z in ((.545,.882),(.533,.86),(.536,.76),(.560,.665),(.61,.610),(.74,.600))] for x in (-.725,-.6,-.35,-.1,0,.1,.35,.6,.725)]
add('Body','Trim',*grid(D2),solid=.010,out=(0,.9,.75),col=BEIGE,uv='grain',sharp=60)
for s in (-1,1): add('Body','Trim',[V3(s*.722,y,z) for y,z in ((.86,.94),(.66,.95),(.545,.92),(.52,.80),(.55,.665),(.60,.61),(.86,.60))],[tuple(range(7))],solid=.01,out=(0,.7,.8),col=DGREY,uv='grain')
def plate(node,o,R,w,h,r,t=.004,**k): return decal(node,'Trim',o,R@V3(1,0,0),R@V3(0,0,1),w,h,r,t=t,**k)
def disc(o,R,r,rc,n=24,**k):
    Q=[(math.cos(2*pi*i/n),math.sin(2*pi*i/n)) for i in range(n)]; u0,v0,u1,v1=rc; mu,mv=(u0+u1)/2,(v0+v1)/2
    V=[R@V3(x*r,0,z*r)+o for x,z in Q]+[R@V3(x*r,.006,z*r)+o for x,z in Q]; F=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return add('Body','Trim',V,F,uvf=[[(mu+x*(u1-u0)/2,mv+z*(v1-v0)/2) for x,z in Q]]+[[(mu,mv)]*n]+[[(mu,mv)]*4]*n,**k)
# instrument pod behind the wheel: big speed dial, rev counter, fuel bar
R=rotx(-20); po=V3(DS[0],.560,.985)
add('Body','Trim',*loft([[R@V3(x*k,y,z*k)+po for x,z in rrect(.360,.150,.060,3)] for y,k in ((.11,.62),(.08,.92),(.02,1.0),(-.050,1.02),(-.058,.99),(-.056,.94),(-.030,.91))]),col=BLK,uv='mt',sharp=50)
disc(R@V3(.058,-.034,.002)+po,R,.061,rect(514,2,252,252),ao=False); disc(R@V3(-.082,-.034,.012)+po,R,.046,rect(770,2,188,188),ao=False); plate('Body',R@V3(-.082,-.036,-.046)+po,R,.075,.020,rect(136,300,192,64),ao=False)
for r,q in ((.0635,.058),(.0485,-.082)): add('Body','Metal',*lathe([(0,r),(.006,r),(.007,r-.004),(0,r-.005)],24,R@V3(q,-.034,.002 if q>0 else .012)+po,R@V3(0,-1,0),closed_prof=True),col=CHROME)
# middle: vents, radio, heater knobs, warning switch
c=V3(0,.520,.845)
add('Body','Trim',*box((0,.553,.800),(.250,.060,.235),.014,1),col=BLK,uv='semi'); f=.522
def vent(x,y,z,w=.105,h=.052):
    add('Body','Trim',*box((x,y,z),(w,.020,h),.008,1),col=BLK,uv='semi'); 
    for i in range(3): add('Body','Trim',*box((x,y-.012,z-.014+.014*i),(w-.018,.010,.004),0,1),col=GREY,uv='semi')
for x in (-.060,.060): vent(x,f+.002,.886)
vent(.640,.522,.880,.10); vent(-.640,.522,.880,.10)
plate('Body',V3(0,f-.0005,.815),np.eye(3),.215,.080,rect(136,128,320,120),ao=False)
for x in (-.075,0,.075): add('Body','Trim',*lathe([(0,.024),(.010,.024),(.012,.018),(.026,.016),(.028,.0002)],14,(x,f,.728),(0,-1,0)),col=GREY,uv='semi')
add('Body','Trim',*box((0,f-.002,.765),(.022,.008,.014),.003,1),col=lin(200,30,24),uv='semi')
add('Body','Trim',*box((-.40,.530,.795),(.34,.012,.13),.006,1),col=DGREY,uv='grain'); add('Body','Trim',*box((-.40,.521,.835),(.09,.010,.014),.004,1),col=BLK,uv='semi')       # glove box
# phone in its holder: this is the driver's meter
Rm=rotz(-16)@rotx(-14); mo=V3(.135,.535,1.022); add('Body','Trim',*box(mo,(.086,.014,.158),.007,1,Rm),col=BLK,uv='gloss'); e_=mo+Rm@V3(0,-.0085,0); plate('Body',e_,Rm,.076,.144,rect(0,128,128,232),t=.003,ao=False)
add('Body','Trim',*tube([mo+V3(0,.008,-.04),V3(.125,.60,.955)],.010,6),col=BLK,uv='semi')
# a small brass bell on the dash
add('Body','Metal',*lathe([(0,.020),(.006,.019),(.018,.011),(.030,.008),(.034,.0002)],10,(-.24,.62,.955),(0,0,1)),col=lin(214,170,84))
# pedals
for x,w in ((DS[0]-.115,.055),(DS[0]+.005,.060),(DS[0]+.105,.040)): add('Body','Metal',*tube([V3(x,.74,.60),V3(x,.665,.430)],.007,5),col=DARKM); add('Body','Rubber',*box((x,.655,.420),(w,.016,.065),.005,1,rotx(-28)),col=RUB)
# inside mirror
q=V3(0,.405,1.325); add('Body','Trim',*tube([V3(0,.435,1.375),q+V3(0,.01,0)],.006,5),col=BLK,uv='semi'); Ri=rotx(8)@rotz(-10)
add('Body','Trim',*loft([[Ri@V3(x*k,y,z*k)+q for x,z in rrect(.215,.062,.026,3)] for y,k in ((.014,.8),(.006,1),(-.006,1))]),col=BLK,uv='semi',sharp=50); add('Body','Metal',*loft([[Ri@V3(x,y,z)+q for x,z in rrect(.200,.050,.022,3)] for y in (-.004,-.0085)]),col=(.95,.96,.97),uv='mirror',ao=False)
for x in (-.34,.34): add('Body','Trim',*box((x,.245,1.392),(.34,.12,.012),.005,1,rotx(-14)),col=LINING,uv='grain')      # sun visors
# ================================================================ STEERING WHEEL (local z of the pivot = the column, towards the driver)
RAKE=64; RS=rotx(RAKE); PIV=V3(DS[0],.215,.955); RR=.182
hb=lambda m,VF,**k: add('Handlebar',m,VF[0]@RS.T+PIV,VF[1],**k)
hb('Trim',tube([V3(RR*math.cos(a),RR*math.sin(a),0) for a in np.linspace(0,2*pi,28,endpoint=False)],.0145,8,closed=True),col=lin(34,34,37),uv='mt',sharp=80)
hb('Trim',loft([[V3(x*k,y*k-.004,z) for x,y in rrect(.150,.110,.040,3)] for z,k in ((-.050,.70),(-.020,1.0),(.004,1.0),(.012,.88))]),col=lin(40,40,44),uv='semi',sharp=50)
for a in (0,180,270):
    c_,s_=math.cos(math.radians(a)),math.sin(math.radians(a)); hb('Trim',sweep([V3(c_*r,s_*r,z) for r,z in ((.050,-.010),(.12,-.012),(RR,-.002))],rrect(.034,.014,.005,1),up=(0,0,1)),col=lin(40,40,44),uv='semi')
hb('Metal',lathe([(.011,.020),(.0145,.018),(.0155,.0002)],14,(0,0,0),(0,0,1)),col=lin(230,170,60))
add('Body','Trim',*loft([[PIV+RS@V3(x*k,y*k,z) for x,y in rrect(.105,.105,.035,2)] for z,k in ((-.045,.85),(-.060,1.0),(-.20,1.0),(-.34,1.05))]),col=BLK,uv='semi',sharp=50)
for s,L in ((-1,.13),(1,.13)): add('Body','Trim',*tube([PIV+RS@V3(s*.045,.01,-.075),PIV+RS@V3(s*(.05+L),.030,-.062)],[.0065,.009],6),col=BLK,uv='semi')
GA=math.radians(14); GP={s:V3(s*RR*math.cos(GA),RR*math.sin(GA),0) for s in (-1,1)}
# ================================================================ WHEELS
def wheel(node,hub,s,n=26):
    """s: side of the outer face"""
    prof=[(.050,.180),(.064,.196),(.0800,.232),(.0790,.258),(.0700,.2790),(.0550,.2880),(.0350,.2897),(.0320,.2820),(.0260,.2820),(.0230,.2900),(.0050,.2900),(.0030,.2825)]
    prof=prof+[(-h,r) for h,r in prof[::-1]]; w=lambda m,VF,**k: add(node,m,VF[0]+hub,VF[1],**k)
    w('Rubber',lathe(prof,n,closed_prof=True),col=RUB,sharp=40)
    w('Metal',lathe([(.052,.180),(.062,.190),(.060,.197),(.050,.186),(-.052,.186),(-.062,.197),(-.062,.190),(-.050,.176)],n,closed_prof=True),col=STEEL,sharp=40)
    # pressed wheel cover with eight openings
    m=32; D=[(.058,.184),(.054,.172),(.058,.160),(.066,.108),(.062,.092),(.056,.060),(.064,.052),(.066,.0002)]
    G=[[V3(s*h,r*math.cos(2*pi*k/m),r*math.sin(2*pi*k/m)) for k in range(m)] for h,r in D]; V,F=grid(G,cv=True,skip=lambda i,j: i==2 and j%4 in (1,2))
    add(node,'Metal',V+hub,F,solid=.005,out=V3(-s*.3,0,0)+hub,col=(.80,.80,.79),sharp=30)
    w('Metal',lathe([(.030,.182),(.020,.14),(-.02,.10),(-.05,.0002)],16,ax=(s,0,0)),col=DARKM)
    w('Trim',lathe([(.066,.026),(.071,.024),(.073,.0002)],14,ax=(s,0,0)),col=GOLD,uv='semi')
HUBS={'WheelFL':V3(-TR,WB,WR),'WheelFR':V3(TR,WB,WR),'WheelRL':V3(-TR,-WB,WR),'WheelRR':V3(TR,-WB,WR)}
for k,h in HUBS.items(): wheel(k,h,np.sign(h[0]))
HINGE=V3(-.785,DB-.004,.650)
exec(open(os.path.join(HERE,'finish.py')).read())
