"""Bhopu - original battery rickshaw.  Run: /home/claude/venvs/blender/bin/python art/erickshaw/build.py
Same space, helpers, wheels and steering as the auto-rickshaw: +Y front, +X right, Z up, origin on the ground at the
wheelbase centre.  Square and honest: a steel tray on three small wheels, tubes, a flat roof with bunting, two benches
that face each other over the battery, and a brass bulb horn."""
import sys, os
HERE=os.path.dirname(os.path.abspath(__file__)); AUTO=os.path.join(os.path.dirname(HERE),'auto'); sys.path.insert(0,AUTO)
from kit import *
import time
T0=time.time(); ROOT=os.path.dirname(os.path.dirname(HERE)); pi=math.pi
BLK=lin(30,30,32); DGREY=lin(52,53,56); GREY=lin(112,113,114); RUB=lin(38,37,37); MAT=lin(58,55,52); RAIL=lin(74,78,80)
AMBER=lin(255,132,8); STEEL=(.62,.62,.61); DARKM=(.20,.20,.20); CHROME=(.86,.86,.85); BRASS=lin(222,168,70)
CREAM=lin(238,228,204); MARI=lin(236,158,26); RED=lin(176,36,40); TEAL=lin(20,120,130); PIPE=lin(240,214,150); SEAT=lin(122,30,40)
DY=.15                                  # this one is longer than the auto by so much at each end
B=lambda m,VF,**k: add('Body',m,*VF,**k)
def louvre(o,w,n,step,d):
    """pressed slots on a panel that looks along -Y (d=-1) or +Y (d=1)"""
    for i in range(n): B('Trim',box((o[0],o[1]+d*.001,o[2]-i*step),(w,.006,.011),0),col=(.004,.004,.004),uv='mt'); B('Paint',box((o[0],o[1]+d*.004,o[2]-i*step+.009),(w+.012,.010,.009),.002,1))
# ================================================================ TRAY
W=.485
B('Paint',box((0,.10,.315),(2*W,1.46,.034),.008,1),col=(.75,.75,.75))
B('Paint',box((0,-1.0,.315),(.76,.78,.030),.008,1),col=(.6,.6,.6))
for s in (-1,1):
    B('Paint',sweep([V3(s*W,y,.318) for y in (.83,.4,0,-.4,-.63)],rrect(.030,.085,.010,1)),sharp=50)
    B('Metal',sweep([V3(s*(W-.02),y,.352) for y in (.72,.3,-.2,-.60)],rrect(.045,.006,.002,1)),col=(.45,.45,.44))
def mat_(x0,x1,y0,y1,n):
    B('Rubber',box(((x0+x1)/2,(y0+y1)/2,.336),(x1-x0,y1-y0,.010),.004,1),col=MAT)
    for i in range(n): x=lerp(x0+.04,x1-.04,i/(n-1)); B('Rubber',box((x,(y0+y1)/2,.343),(.012,y1-y0-.04,.006),.002,1),col=MAT)
mat_(-.43,.43,.50,.80,9); mat_(-.45,.45,-.60,-.215,9)
# ---------------------------------------------------------------- front: leg shield, apron with lamp, screen
B('Paint',grid([[V3(x,lerp(.835,.925,t),lerp(.33,.60,t)) for t in (0,.5,1)] for x in np.linspace(-.47,.47,5)]),solid=.010,out=(0,.2,.6))
B('Paint',box((0,1.02,.585),(.90,.22,.016),.006,1),col=(.8,.8,.8))
def ap(u,z):
    x=u*lerp(.455,.475,(z-.57)/.42); n=1.10+.045*math.sin(pi*min(1,max(0,(z-.57)/.50)))
    return V3(x,n-.175*abs(u)**3.2-.02*abs(u),z)
US=[-1,-.93,-.82,-.66,-.46,-.24,0,.24,.46,.66,.82,.93,1]; ZS=[.57,.62,.72,.84,.93,.985]
B('Paint',grid([[ap(u,z) for z in ZS] for u in US]),solid=.012,out=(0,.3,.75),sharp=50)
for z in (.57,.985): B('Rubber',tube([ap(u,z) for u in US],.010,5),col=RUB)
for s in (-1,1):
    B('Rubber',tube([ap(s,z) for z in ZS],.010,5),col=RUB); B('Paint',grid([[ap(s,z)-V3(0,k,0)+V3(s*.004*min(1,k*20),0,0) for z in ZS] for k in (0,.05,.115)]),solid=.010,out=(0,.8,.78)); B('Rubber',tube([ap(s,z)-V3(-s*.004,.115,0) for z in ZS],.009,5),col=RUB)
    B('Trim',sweep([ap(s*u,.90)+V3(0,.004,0) for u in (.30,.45,.62,.78,.90,.97)],rrect(.010,.030,.004,1)),col=CREAM,uv='semi',sharp=60)
    B('Trim',sweep([ap(s*u,.645)+V3(0,.004,0) for u in (.44,.62,.78,.90,.97)],rrect(.010,.030,.004,1)),col=CREAM,uv='semi',sharp=60)
LAMP=(0,1.165,.790); L0=V3(*LAMP); lx=V3(0,1,-.04)
B('Paint',lathe([(-.06,.128),(-.01,.124),(.010,.116),(.018,.106),(.010,.098),(-.06,.098)],24,L0,lx),sharp=45)
B('Metal',lathe([(.0,.100),(.022,.100),(.030,.096),(.031,.090),(.024,.086),(.0,.086)],24,L0,lx,closed_prof=True),col=CHROME)
B('Trim',lathe([(-.050,.100),(-.085,.080),(-.095,.040),(-.097,.0002)],16,L0,lx),col=BLK,uv='mt')
LP=[(.0,.0845),(.022,.0845),(.030,.070),(.036,.045),(.039,.020),(.0395,.0002)]; V,F=lathe(LP,24,L0,lx); ru=np.cross(V3(0,0,1),lx); ru/=np.linalg.norm(ru); rw=np.cross(lx,ru)
add('Body','LightFront',V,F,uvf=[[(.5+(V[k]-L0)@ru/.172,.5+(V[k]-L0)@rw/.172) for k in f] for f in F],ao=False,sharp=60,out=tuple(L0))
decal('Body','Trim',V3(0,ap(0,.63)[1]+.014,.628),(-1,0,0),(0,.05,1),.34,.080,rect(0,0,512,120),t=.004)
B('Metal',box((0,ap(0,.63)[1]+.003,.628),(.30,.016,.05),.003,1),col=DARKM)
for s in (-1,1):
    p=ap(s*.80,.80); q=V3(s*.55,1,0); q/=np.linalg.norm(q)
    B('Trim',lathe([(-.02,.036),(.010,.036),(.014,.032)],12,p,q,cap=True),col=BLK,uv='semi'); B('Trim',lathe([(.012,.031),(.026,.029),(.033,.021),(.036,.0002)],12,p,q),col=AMBER,uv='gloss',ao=False,sharp=60)
# steel guard around the nose
P=crom([V3(-.40,.93,.50),V3(-.42,1.12,.50),V3(-.30,1.235,.505),V3(0,1.262,.51),V3(.30,1.235,.505),V3(.42,1.12,.50),V3(.40,.93,.50)],3); B('Metal',tube(P,.0135,7),col=CHROME)
for s in (-1,1): B('Metal',tube([V3(s*.30,1.235,.505),V3(s*.30,1.135,.60)],.009,6),col=CHROME)
# windscreen
def ws(u,z): return V3(u*lerp(.470,.462,(z-.985)/.64),lerp(.945,.880,(z-.985)/.64)+.085*(1-abs(u)**2.4)*lerp(1,.75,(z-.985)/.64),z)
uu=[-1,-.7,-.35,0,.35,.7,1]; fr=[ws(u,.995) for u in uu]+[ws(1,z) for z in (1.2,1.42)]+[ws(u,1.63) for u in uu[::-1]]+[ws(-1,z) for z in (1.42,1.2)]
B('Paint',tube(fr,.018,7,closed=True)); q=[p*V3(.968,1,1)+V3(0,0,(.018 if p[2]<1.1 else -.018 if p[2]>1.6 else 0)) for p in fr]; B('Rubber',tube(q,.009,5,closed=True),col=RUB)
B('Glass',grid([[ws(u*.968,z) for z in (1.012,1.31,1.612)] for u in uu]),out=(0,0,1.3),ao=False)
B('Metal',tube(crom([ws(.25,.985)+V3(0,.02,0),ws(.17,1.06)+V3(0,.022,0),ws(-.12,1.27)+V3(0,.016,0)],3),.0042,5),col=DARKM); B('Rubber',sweep([ws(lerp(-.40,.16,t),lerp(1.215,1.315,t))+V3(0,.010,0) for t in np.linspace(0,1,5)],rrect(.010,.008,.002,1),up=(0,1,.3)),col=RUB)
# name board over the screen
d=V3(0,-.12,1); decal('Body','Trim',V3(0,.957,1.672),(-1,0,0),d,.42,.060,rect(0,376,512,96),t=.012)
# ================================================================ TUBES AND ROOF
RT=lambda x,y: 1.735+.035*(1-(x/.56)**2)-.010*((y+.20)/1.2)**2
for s in (-1,1):
    B('Metal',tube(crom([V3(s*.470,.900,.985),V3(s*.476,.862,1.55),V3(s*.476,.835,1.690)],2),.0150,7),col=RAIL)
    B('Metal',tube([V3(s*.482,.085,.33),V3(s*.482,.085,1.700)],.0150,7),col=CHROME)
    B('Metal',tube([V3(s*.482,-1.30,.60),V3(s*.482,-1.335,1.690)],.0150,7),col=CHROME)
    B('Metal',tube([V3(s*.484,y,1.695) for y in (.90,.3,-.4,-1.0,-1.36)],.0125,6),col=RAIL)
    for z in (.86,1.06): B('Metal',tube(crom([V3(s*.482,-1.31,z),V3(s*.505,-1.1,z),V3(s*.505,-.80,z),V3(s*.495,-.665,z-.03)],2),.0115,6),col=CHROME)
    B('Metal',tube([V3(s*.495,-.665,1.032),V3(s*.495,-.665,.61)],.0115,6),col=CHROME)
for y in (.85,.085,-.62,-1.335): B('Metal',tube([V3(x,y,1.695) for x in (-.484,.484)],.0115,6),col=RAIL)
B('Metal',tube([V3(.482,.085,.80),V3(.495,-.665,.80)],.0105,6),col=CHROME); B('Metal',tube([V3(.482,.085,1.02),V3(.495,-.665,1.02)],.0105,6),col=CHROME)   # the traffic side stays closed
XS=[-.575,-.56,-.50,-.30,0,.30,.50,.56,.575]; YS=[1.005,.98,.80,.35,-.20,-.75,-1.25,-1.44,-1.465]
def rf(x,y): e=(.030 if abs(x)>.57 else 0)+(.030 if y>1 or y<-1.46 else 0); return V3(x,y,RT(x,y)-e)
B('Seat',grid([[rf(x,y) for x in XS] for y in YS]),solid=.018,out=(0,-.2,1.0),col=CREAM,inner=('Seat',lin(196,186,164)),sharp=50)
for y in (.35,-.20,-.75): B('Seat',tube([rf(x,y)+V3(0,0,.004) for x in XS[1:-1]],1,4,flat=(.004,.012)),col=MARI)
hem=[rf(-.575,y) for y in YS]+[rf(x,-1.465) for x in XS[1:-1]]+[rf(.575,y) for y in YS[::-1]]+[rf(x,1.005) for x in XS[1:-1][::-1]]
B('Seat',tube([p+V3(0,0,-.010) for p in hem],.013,5,closed=True),col=MARI)
# bunting all round
def pennants(a,b,n,out):
    a,b=V3(*a),V3(*b)
    for i in range(n):
        p,q=lerp(a,b,i/n),lerp(a,b,(i+1)/n); m=(p+q)/2-V3(0,0,.105); c=(MARI,RED,CREAM,TEAL)[i%4]; o=np.array(out,float)*.003
        V=[p+o,q+o,m+o,p-o,q-o,m-o]; B('Seat',(np.array(V),[(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)]),col=c,sharp=20)
z=RT(.575,0)-.046
for s in (-1,1): pennants((s*.578,.99,z),(s*.578,-1.45,z),24,(1,0,0))
pennants((-.56,-1.468,z),(.56,-1.468,z),11,(0,1,0)); pennants((-.56,1.010,z),(-.23,1.010,z),3,(0,1,0)); pennants((.23,1.010,z),(.56,1.010,z),3,(0,1,0))
# rolled-up rain curtain at the back and sides
B('Seat',tube([V3(x,-1.35,1.640+.004*math.sin(x*30)) for x in np.linspace(-.44,.44,7)],[.014,.030,.033,.031,.033,.030,.014],8),col=lin(60,120,126))
for x in (-.25,.25): B('Seat',tube([V3(x-.011,-1.35,1.640),V3(x+.011,-1.35,1.640)],.0355,8),col=MARI)
# ================================================================ SEATS
def base(y,d): B('Paint',box((0,y,.455),(.88,d,.262),.012,1))
base(.315,.30); base(-.055,.26)
pad('Body',.92,.36,.120,7,(0,.315,.592),rows=3,cols=2,col=SEAT,pipe=PIPE,groove=.012)
pad('Body',.92,.30,.105,7,(0,-.065,.592),rows=2,cols=2,col=SEAT,pipe=PIPE,groove=.012)
for z_ in (.78,1.10): B('Metal',tube([V3(x,.085,z_) for x in (-.482,.482)],.0125,6),col=RAIL)
pad('Body',.86,.28,.055,7,(0,.100,.935),rot=rotz(180)@rotx(82),rows=2,cols=2,col=SEAT,pipe=PIPE,groove=.010)
pad('Body',.86,.28,.055,7,(0,.070,.935),rot=rotx(82),rows=2,cols=2,col=SEAT,pipe=PIPE,groove=.010)
pad('Body',.96,.55,.135,7,(0,-.930,.592),rows=3,cols=2,col=SEAT,pipe=PIPE,groove=.014,puff=.014)
pad('Body',.94,.50,.085,7,(0,-1.245,.965),rot=rotz(180)@rotx(78),rows=3,cols=2,col=SEAT,pipe=PIPE,groove=.013,puff=.014,cross=[.72])
# battery locker under the rear bench
B('Paint',box((0,-.950,.455),(.76,.60,.262),.012,1)); louvre((0,-.650,.545),.30,4,.034,1)
decal('Body','Trim',V3(.265,-.648,.460),(-1,0,0),(0,0,1),.15,.075,rect(512,264,256,128),t=.003)
B('Metal',box((-.27,-.645,.455),(.05,.012,.05),.006,1),col=CHROME)                                 # lock
# ================================================================ TAIL
def tb(u,z): x=u*.500; return V3(x,-1.355+.05*max(0,abs(u)-.80)**1.6*8-.012*(1-abs(u)**2),z)
TU=[-1,-.95,-.88,-.80,-.5,0,.5,.80,.88,.95,1]
B('Paint',grid([[tb(u,z_) for z_ in (.375,.45,.60,.75,.845)] for u in TU]),solid=.012,out=(0,-.8,.6),sharp=50)
for z_ in (.375,.845): B('Metal',tube([tb(u,z_) for u in TU],.0110,6),col=CHROME)
for s in (-1,1):
    B('Paint',grid([[V3(s*.500,y,z_) for z_ in (.60,.72,.845)] for y in (-1.31,-1.1,-.85,-.665)]),solid=.010,out=(0,-1.0,.7)); B('Rubber',tube([V3(s*.500,-1.31,.845),V3(s*.500,-.665,.845),V3(s*.500,-.665,.60)],.009,5),col=RUB)
    B('Trim',sweep([V3(s*.505,y,.745) for y in (-1.28,-1.0,-.70)],rrect(.008,.030,.0035,1)),col=CREAM,uv='semi',sharp=60)
    # mudguard over the wheel
    c=V3(s*.455,-1.15,.23); B('Paint',grid([[c+V3(x,.272*math.cos(a),.272*math.sin(a)-(.012 if abs(x)>.07 else 0)) for x in (-.076,-.070,.0,.070,.076)] for a in np.linspace(.10,pi-.10,13)]),solid=.006,out=tuple(c),sharp=55)
    G=[[c+V3(x,-.272-.012*t,-.03-.095*t) for t in (0,.5,1)] for x in (-.065,0,.065)]; B('Rubber',grid(G),solid=.006,out=tuple(c),col=RUB)
    # lamps
    o=V3(s*.415,-1.350,.640)
    B('Trim',box(o,(.110,.050,.215),.012,1),col=BLK,uv='semi'); B('LightRear',box(o+V3(0,-.024,.042),(.090,.026,.100),.010,1),col=(1,1,1),ao=False)
    B('Trim',box(o+V3(0,-.024,-.036),(.090,.024,.042),.009,1),col=AMBER,uv='gloss',ao=False); B('Trim',box(o+V3(0,-.024,-.080),(.090,.022,.032),.008,1),col=(.75,.75,.73),uv='gloss',ao=False)
    decal('Body','Trim',V3(s*.28,-1.3695,.405),(1,0,0),(0,0,1),.20,.030,rect(0,336,256,32),t=.003)
decal('Body','Trim',V3(0,-1.372,.520),(1,0,0),(0,0,1),.40,.094,rect(0,0,512,120),t=.004); B('Metal',box((0,-1.366,.578),(.11,.024,.016),.005,1),col=DARKM)
louvre((0,-1.368,.775),.40,4,.034,-1)
# board behind the backrest with the line that every truck has
B('Paint',box((0,-1.338,1.045),(.94,.018,.345),.010,1)); decal('Body','Trim',V3(0,-1.3495,1.045),(1,0,0),(0,0,1),.84,.194,rect(512,392,512,118),t=.003)
P=crom([V3(-.44,-1.36,.44),V3(-.44,-1.44,.43),V3(-.38,-1.462,.43),V3(.38,-1.462,.43),V3(.44,-1.44,.43),V3(.44,-1.36,.44)],3); B('Metal',tube(P,.0145,7),col=CHROME)
# ================================================================ DASH, HORN, MIRRORS
B('Trim',box((0,.965,.955),(.86,.150,.045),.012,2),col=DGREY,uv='grain')
def disc(o,R,r,rc,n=28,**k):
    P=[(math.cos(2*pi*i/n),math.sin(2*pi*i/n)) for i in range(n)]; u0,v0,u1,v1=rc; mu,mv=(u0+u1)/2,(v0+v1)/2
    V=[R@V3(x*r,0,z*r)+o for x,z in P]+[R@V3(x*r,.006,z*r)+o for x,z in P]; F=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    uv=[[(mu+x*(u1-u0)/2,mv+z*(v1-v0)/2) for x,z in P]]+[[(mu,mv)]*n]+[[(mu,mv)]*4]*n
    return add('Body','Trim',V,F,uvf=uv,**k)
R=rotx(-26); o=V3(.0,.975,1.030); B('Trim',box(o,(.190,.070,.135),.022,2,R),col=BLK,uv='semi')
disc(R@V3(0,-.0365,0)+o,R,.054,rect(514,2,252,252),ao=False,tag='dial'); B('Metal',lathe([(0,.058),(.006,.058),(.008,.055),(.006,.052),(0,.052)],20,R@V3(0,-.0365,0)+o,R@V3(0,-1,0),closed_prof=True),col=CHROME)
for i,c_ in enumerate((lin(40,170,70),lin(40,170,70),lin(40,170,70),lin(230,140,20),lin(60,20,16))): B('Trim',box(R@V3(.078,-.036,.044-.020*i)+o,(.020,.008,.013),.002,1,R),col=c_,uv='gloss',ao=False)   # charge
mo=V3(-.290,.960,1.048); MR=rotz(-14)@rotx(-10)
B('Trim',box(mo,(.176,.075,.132),.010,1,MR),col=lin(34,36,40),uv='semi'); e=mo+MR@V3(0,-.0385,0); decal('Body','Trim',e,MR@V3(1,0,0),MR@V3(0,0,1),.156,.114,rect(768,0,256,192),t=.004,ao=False,tag='meter')
# brass bulb horn on the right post: the thing the game is named after
h0=V3(.520,.845,1.180); hd=V3(.05,1,.02)
B('Metal',lathe([(-.02,.010),(.05,.012),(.11,.017),(.155,.030),(.185,.052),(.198,.068),(.202,.069),(.194,.058),(.15,.024),(.10,.010)],16,h0,hd),col=BRASS,sharp=60)
B('Rubber',lathe([(-.135,.0002),(-.130,.020),(-.105,.036),(-.070,.040),(-.040,.028),(-.022,.012),(-.015,.012)],12,h0,hd),col=lin(120,20,22)); B('Metal',box((.500,.855,1.180),(.05,.022,.022),.004,1),col=CHROME)
for s in (-1,1):
    p=V3(s*.476,.875,1.36); m=V3(s*.600,.905,1.395)
    B('Metal',tube(crom([p,p+V3(s*.05,.02,.01),m+V3(0,.012,-.02),m+V3(0,.012,.0)],3),.0055,6),col=DARKM); Rm=rotz(-s*12)
    O=[(math.copysign(abs(math.cos(a))**.7,math.cos(a))*.046,math.copysign(abs(math.sin(a))**.7,math.sin(a))*.068) for a in np.linspace(0,2*pi,12,endpoint=False)]
    B('Trim',loft([[Rm@V3(x*k,y,z_*k)+m for x,z_ in O] for y,k in ((.026,.45),(.022,.75),(.008,.98),(-.006,1),(-.010,.95))]),col=BLK,uv='semi',sharp=50); B('Metal',loft([[Rm@V3(x*.88,y,z_*.88)+m for x,z_ in O] for y in (-.006,-.0118)]),col=(.95,.96,.97),uv='mirror',tag='mirror',ao=False)
B('Metal',tube([V3(.20,.80,.45),V3(.20,.755,.405)],.007,6),col=DARKM); B('Rubber',box((.20,.745,.40),(.075,.016,.055),.005,1,rotx(-30)),col=RUB)
# ================================================================ UNDERNEATH: rails, axle, hub motor, springs
for s in (-1,1):
    B('Metal',sweep([V3(s*.27,.78,.285),V3(s*.27,-.5,.285),V3(s*.27,-1.32,.300)],rrect(.04,.05,.006,1)),col=DARKM)
    for k in range(3): B('Metal',sweep([V3(s*.33,-.82-.05*k,.262-.010*k),V3(s*.33,-1.15,.215-.010*k),V3(s*.33,-1.46+.05*k,.285-.022*k)],rrect(.045,.008,.002,1)),col=DARKM)
B('Metal',tube([V3(-.42,-1.15,.23),V3(.42,-1.15,.23)],.024,8),col=DARKM); B('Metal',lathe([(-.10,.0002),(-.10,.075),(-.08,.088),(.08,.088),(.10,.075),(.10,.0002)],14,V3(.05,-1.15,.232),(1,0,0)),col=(.34,.34,.33))
B('Metal',lathe([(0,.0002),(0,.058),(.16,.058),(.17,.04),(.17,.0002)],12,V3(.05,-1.06,.250),(0,1,0)),col=lin(40,90,120))
# ================================================================ STEERING AND WHEELS: the auto's, moved forward
src=open(os.path.join(AUTO,'build.py')).read(); src=src[src.index('# ================================================================ STEERING'):src.index("exec(open(os.path.join(HERE,'finish.py'))")]
old="XR=.575; HRL,HRR=V3(-XR,-1.0,.23),V3(XR,-1.0,.23)"; assert old in src
exec(src.replace(old,"XR=.455; HRL,HRR=V3(-XR,-1.15,.23),V3(XR,-1.15,.23)"))
for c in CH:
    if c.node in ('Handlebar','WheelF'): c.V=c.V+V3(0,DY,0)
HUB=HUB+V3(0,DY,0); PIV=PIV+V3(0,DY,0); GP={k:v+V3(0,DY,0) for k,v in GP.items()}
exec(open(os.path.join(HERE,'finish.py')).read())
