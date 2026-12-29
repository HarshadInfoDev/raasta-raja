"""Police car and ambulance of Bhopu, made in code: original shapes, no real maker, force or service.
Run: <blender python> art/emergency/build.py [police_car|ambulance]
Blender space: +Y front, +X right, Z up, origin on the ground between the axles. One atlas material plus lamps and beacons."""
import os, sys
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,os.path.join(HERE,'..','auto'))
import kit
from kit import *
ROOT=os.path.dirname(os.path.dirname(HERE)); pi=math.pi
MATS=('Body','LightFront','LightRear','BeaconA','BeaconB')
for m in MATS: kit.TILE[m]=1
SWT={'paint':0,'semi':1,'rough':2,'glass':3,'metal':4}
WHITE=lin(236,236,232); BLK=lin(26,26,28); DARK=lin(52,53,56); GLASS=(.012,.017,.021); BLUE=lin(28,58,150); YEL=lin(242,186,24); RED=lin(190,26,28); STEEL=(.36,.36,.37); RUB=lin(34,33,33); AMB=lin(255,132,8); FLOOR=lin(110,116,120); LINER=lin(214,218,216)
HI=True
def A(node,VF,col,sw='paint',mat='Body',**k):
    """adds a part; sw is a plain swatch of the atlas, col a colour or a function of the face centre"""
    c=add(node,mat,VF[0],VF[1],**k); c.colf=col if callable(col) else None; c.col=(1,1,1) if c.colf else col; c.two=False
    if 'uvf' not in k: u=((SWT[sw]+.5)/8,.0625); c.UV=[[u]*len(f) for f in c.F]
    return c
def pic(node,VF,I,J,r,col=(1,1,1),flip=False,mat='Body',**k):
    """a picture laid on a grid of I x J points"""
    x,y,w,h=r; N=1024; uv=[]
    for f in VF[1]:
        q=[]
        for a in f: i,j=divmod(a,J); u=i/(I-1); u=1-u if flip else u; q.append(((x+1+(w-2)*u)/N,1-(y+h-1-(h-2)*j/(J-1))/N))
        uv.append(q)
    c=A(node,VF,col,mat=mat,uvf=uv,**k); c.ao=k.get('ao',True); return c
def pch(xs,ys): return lambda x: float(np.interp(x,xs,ys)) if xs[0]<xs[-1] else float(np.interp(x,xs[::-1],ys[::-1]))
def smooth(xs,ys):
    from scipy.interpolate import PchipInterpolator as Pc
    q=sorted(zip(xs,ys)); f=Pc([a for a,_ in q],[b for _,b in q]); a,b=q[0][0],q[-1][0]; return lambda x: float(f(min(max(x,a),b)))
mir=lambda p,s: V3(p[0]*s,p[1],p[2])

class Shell:
    """lower body: the plan outline changes with height; superellipse nose and tail"""
    def __init__(s,wb,ar,wr,half,yf,yr,nf,nr,belt,zlo,tope=.03): s.wb,s.ar,s.wr,s.half,s.yf,s.yr,s.nf,s.nr,s.belt,s.zlo,s.tope=wb,ar,wr,half,yf,yr,nf,nr,belt,zlo,tope
    def side(s,y,z,e=0.):
        X=s.half(z)-e; q=.010*math.exp(-((math.hypot(abs(y)-s.wb,z-s.wr)-s.ar)/.04)**2)
        if y>s.wb: t=min(1,(y-s.wb)/(s.yf(z)-e-s.wb)); return V3((X+q)*(1-t**s.nf)**(1/s.nf),y,z)
        if y<-s.wb: t=min(1,(-y-s.wb)/(-s.yr(z)-e-s.wb)); return V3((X+q)*(1-t**s.nr)**(1/s.nr),y,z)
        return V3(X+q,y,z)
    def front(s,xf,z,e=0.): t=(1-abs(xf)**s.nf)**(1/s.nf); return V3((s.half(z)-e)*xf,s.wb+t*(s.yf(z)-e-s.wb),z)
    def rear(s,xf,z,e=0.): t=(1-abs(xf)**s.nr)**(1/s.nr); return V3((s.half(z)-e)*xf,-s.wb+t*(s.yr(z)+e+s.wb),z)
    def rearx(s,x,z,e=0.): return s.rear(math.copysign(min(1,abs(x)/(s.half(z)-e)),x) if x else 0.,z,e)
    def col(s,k,f,mid):
        """point of column k at row fraction f; rows above `mid` keep their height over the wheel arches"""
        kind,v=k; ee=s.tope*sstep(.88,1.,f)
        def zz(y,zb):
            zt=s.belt(y); zm=min(mid,zt-.05); return lerp(zb,zm,f/.5) if f<.5 else lerp(zm,zt,(f-.5)/.5)
        if kind in('f','r','R'):
            g=dict(f=s.front,r=s.rear,R=s.rearx)[kind]; z=.6
            for _ in range(4): z=zz(g(v,z)[1],s.zlo)
            return g(v,z,ee)
        y=v; zb=s.zlo
        if kind=='a': c=s.wb if v>0 else -s.wb; a=math.radians(abs(v)); y=c+s.ar*math.cos(a); zb=max(s.zlo,s.wr+s.ar*math.sin(a))
        return s.side(y,zz(y,zb),ee)
    def cols(s,xf,arch,mids,tail,rear):
        """right half, front centre to rear centre"""
        aa=[math.degrees(math.asin((s.zlo-s.wr)/s.ar))]; a0=max(aa[0],-20)
        an=[a0+(180-2*a0)*t for t in np.linspace(0,1,arch)]
        return [('f',x) for x in xf]+[('y',s.wb+s.ar+.012)]+[('a',max(.01,a) if a>=0 else a) if 0 else ('A',(1,a)) for a in an]+[('y',y) for y in mids]+[('A',(-1,a)) for a in an]+[('y',y) for y in tail]+rear
def shell_point(S,k,f,mid):
    if k[0]=='A':
        sg,a=k[1]; a=math.radians(a); y=sg*S.wb+S.ar*math.cos(a); zb=max(S.zlo,S.wr+S.ar*math.sin(a)); zt=S.belt(y); zm=min(mid,zt-.05); z=lerp(zb,zm,f/.5) if f<.5 else lerp(zm,zt,(f-.5)/.5); return S.side(y,z,S.tope*sstep(.88,1.,f))
    return S.col(k,f,mid)
def around(right): return [(1,k) for k in right]+[(-1,k) for k in right[-2:0:-1]]     # closed ring; both centre columns are shared
def ribbon(a,b,o): return grid([[p+o,q+o] for p,q in zip(a,b)])
def seam(node,S,ys_or_z,vertical,at,s,w=.0045):
    """thin dark door gap on the side"""
    P=[(at,z) for z in ys_or_z] if vertical else [(y,at) for y in ys_or_z]
    a=[mir(S.side(y-(w if vertical else 0),z-(0 if vertical else w),-.0025),s) for y,z in P]; b=[mir(S.side(y+(w if vertical else 0),z+(0 if vertical else w),-.0025),s) for y,z in P]
    A(node,grid(list(zip(a,b))),(.01,.01,.01),'rough',out=(0,P[0][0],.8),ao=False)
def wheel(node,hub,s,r,w,n,hi=True):
    rim=r*.66; h=w/2
    T=[(h*.75,rim),(h,rim+.025),(h,r-.03),(h*.72,r),(-h*.72,r),(-h,r-.03),(-h*.75,rim)] if hi else [(h,rim),(h,r-.01),(-h,r-.01),(-h,rim)]
    A(node,merge(lathe(T,n)),RUB,'rough',out=lambda c: Vector((0,c[1]*.8,c[2]*.8)),sharp=50); CH[-1].V+=hub; 
    D=[(h*.80,rim*1.0),(h*.62,rim*.93),(h*.90,rim*.55),(h*.70,rim*.30),(h*.95,rim*.26),(h*.95,.0002)] if hi else [(h*.8,rim),(h*.8,.0002)]
    c=A(node,lathe([(s*a,b) for a,b in D],n),(lambda c,h0=hub: STEEL),'metal',out=(-s*.5,0,0),sharp=35); c.colf=None; c.col=STEEL; c.V=c.V+hub
    if hi: c=A(node,lathe([(-s*h*.7,rim),(-s*h*.2,.0002)],n),DARK,'rough',out=(s*.6,0,0)); c.V=c.V+hub
def lamp(S,x,z,a,b,mat,g,col=(1,1,1),r=None,dome=.012,n=14,node='Body',sw='glass'):
    for s in (-1,1):
        f=lambda u,v,e: mir(g(u,v,e),s); pt=lambda k,t,e: f(x+a*k*math.copysign(abs(math.cos(t))**.5,math.cos(t)),z+b*k*math.copysign(abs(math.sin(t))**.5,math.sin(t)),e)
        G=[[pt(k,2*pi*i/n,-e) for i in range(n)] for k,e in ((1.10,.001),(1.06,.010),(1.0,.006))]; o=lambda c,s=s: Vector((c[0]*.8,c[1]*.8,c[2]))
        if HI: A(node,grid(G,cv=True),BLK,'semi',out=o,ao=False)
        V=[f(x,z,-.006-dome)]+[pt(1.,2*pi*i/n,-.006) for i in range(n)]; F=[(0,1+i,1+(i+1)%n) for i in range(n)]; uvf=None
        if r: X,Y,W,H_=r; uvf=[[((X+W*(.5+.47*q[0]))/1024,1-(Y+H_*(.5+.47*q[1]))/1024) for q in ((0,0),(math.cos(2*pi*i/n),math.sin(2*pi*i/n)),(math.cos(2*pi*(i+1)/n),math.sin(2*pi*(i+1)/n)))] for i in range(n)]
        A(node,(V,F),col,sw,mat=mat,out=o,ao=False,sharp=80,**({'uvf':uvf} if uvf else {}))
def lightbar(z,y,half):
    A('Body',box((0,y,z+.030),(half*2+.04,.26,.05),.012,1),BLK,'semi'); A('Body',box((0,y,z+.085),(.20,.20,.085),.02,1),LINER,'paint')
    for s,m in ((-1,'BeaconA'),(1,'BeaconB')):
        A('Body',loft([[V3(s*x,y+u*k,z+.055+v*k2) for u,v in ((-.115,0),(-.10,.075),(-.06,.10),(.06,.10),(.10,.075),(.115,0))] for x,k,k2 in ((.105,1,1),(half-.04,1,1),(half,.7,.7))]),(1,1,1),'glass',mat=m,ao=False)
    for s in (-1,1): A('Body',box((s*(half-.10),y,z-.01),(.05,.10,.05),.0),BLK,'semi')
def plates(S,r,zf,zr,xr=0.):
    x,y,w,h=r
    for front in (1,0):
        z=zf if front else zr; c=S.front(0,z,-.012) if front else S.rear(0,z,-.012); wd,hh=.40,.092
        if HI: A('Body',box(c+V3(0,-.005 if front else .005,0),(wd+.02,.016,hh+.02),.0),BLK,'semi')
        sx=-1 if front else 1; yy=c[1]+(.006 if front else -.006)
        pic('Body',grid([[V3(sx*(-wd/2+wd*i),yy,z-hh/2+hh*j) for j in (0,1)] for i in (0,1)]),2,2,r,out=(0,0,z),ao=False)
def sidepic(f,y0,y1,z0,z1,r,n=4,m=2,node='Body',e=-.004,col=WHITE):
    """lettering on both sides, readable from outside: front is to the left on the left side and to the right on the right side"""
    if not HI: e-=.012; n=max(n,5)
    for s in (-1,1):
        ys=np.linspace(max(y0,y1),min(y0,y1),n) if s<0 else np.linspace(min(y0,y1),max(y0,y1),n)
        pic(node,grid([[mir(f(y,z,e),s) for z in np.linspace(z0,z1,m)] for y in ys]),n,m,r,col=col,out=(0,(y0+y1)/2,(z0+z1)/2),ao=False)
exec(open(HERE+'/shapes.py').read())
exec(open(HERE+'/finish.py').read())
