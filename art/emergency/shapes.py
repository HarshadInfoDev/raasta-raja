# the two bodies. Executed inside build.py; each function fills CH and returns wheel hubs, door hinges and named points
class Cabin:
    """everything above the belt line: rings from the belt to the roof edge, windows are cells of the same surface"""
    def __init__(s,X,yF,yR,bf,br,belt,rail,barrel=.018): s.X,s.yF,s.yR,s.bf,s.br,s.belt,s.rail,s.barrel=X,yF,yR,bf,br,belt,rail,barrel
    def z(s,y,w): return lerp(s.belt(y),s.rail(y),w)
    def half(s,w,e=0.): return lerp(s.X[0],s.X[1],w)+s.barrel*math.sin(pi*min(max(w,0),1))-e
    def pt(s,k,w,e=0.):
        kind,v=k; X=s.half(w,e)
        if kind=='f': y=lerp(s.yF[0],s.yF[1],w)-e-s.bf*abs(v)**2.6; return V3(X*v,y,s.z(y,w))
        if kind in('r','R'): q=v if kind=='r' else v/X; y=lerp(s.yR[0],s.yR[1],w)+e+s.br*abs(q)**2.6; return V3(X*q,y,s.z(y,w))
        y=lerp(v[0],v[1],w); return V3(X,y,s.z(y,w))
    def flat(s,y,z,e=0.): w=(z-s.belt(y))/(s.rail(y)-s.belt(y)); return V3(s.half(w,e),y,z)
def lower(S,cols,F,mid,colf,skip=None):
    ring=around(cols); n=len(ring); G=[[mir(shell_point(S,k,f,mid),s) for f in F] for s,k in ring]
    c0=Vector((0,0,.7)); o=lambda c: Vector((c[0]*.6,c[1]*.75,min(c[2],.75)))
    A('Body',grid(G,cu=True,skip=(lambda i,j: skip(ring[i][1],ring[(i+1)%n][1],j)) if skip else None),colf,out=o,sharp=42)
def cabin(C,cols,W,glass,colf,gcol,ledge,dome,skip=None,roofc=WHITE):
    ring=around(cols); n=len(ring); R=[[mir(C.pt(k,0.,-ledge)+V3(0,0,-.006),s) for s,k in ring]]+[[mir(C.pt(k,w),s) for s,k in ring] for w in W]
    G=np.array(R).transpose(1,0,2); g=lambda i,j: j>0 and glass(ring[i][1],ring[(i+1)%n][1],j-1); sk=lambda i,j: skip and skip(ring[i][1],ring[(i+1)%n][1],max(0,j-1)); o=lambda c: Vector((c[0]*.5,c[1]*.6,min(c[2],1.2)))
    A('Body',grid(G,cu=True,skip=lambda i,j: g(i,j) or sk(i,j)),colf,out=o,sharp=50)
    kinds={}
    for i in range(n):
        for j in range(len(W)):
            if g(i,j): kinds.setdefault(gcol(ring[i][1],ring[(i+1)%n][1]),set()).add((i,j))
    for col,cells in kinds.items(): A('Body',grid(G,cu=True,skip=lambda i,j: (i,j) not in cells),col,'glass',out=o,sharp=50)
    top=[np.array(R[-1])]; cen=top[0].mean(0)
    for k,dz in dome: q=top[0]*[k,1-(1-k)*.45,1]; q[:,1]+=cen[1]*(1-k)*.45; q[:,2]+=dz; top.append(q)
    V=np.array(top).transpose(1,0,2); VF=grid(V,cu=True); L=[mir_i for mir_i in range(n)]; m=len(dome); last=[i*(m+1)+m for i in range(n)]; h=n//2
    F=list(VF[1])+[(last[i],last[i+1],last[(n-i-1)%n],last[(n-i)%n]) for i in range(1,h)]+[(last[0],last[1],last[n-1])]
    A('Body',(VF[0],F),roofc,out=lambda c: Vector((c[0]*.8,c[1]*.9,1.)),sharp=50)
def wells(S,x1,x0):
    for s in (-1,1):
        for c in (S.wb,-S.wb):
            Q=[(c+S.ar*1.03*math.cos(a),S.wr+S.ar*1.03*math.sin(a)) for a in np.linspace(-.2,pi+.2,9 if HI else 6)]
            A('Body',grid([[V3(s*x,y,z) for y,z in Q] for x in (x1,x0)]),BLK,'rough',out=lambda q,c=c: Vector((q[0],2*q[1]-c,2*q[2]-S.wr)))
            V=[V3(s*x0,c,S.wr)]+[V3(s*x0,y,z) for y,z in Q]; A('Body',(V,[(0,i,i+1) for i in range(1,len(Q))]),BLK,'rough',out=(0,c,.4))
def deck(S,cols,crown,y0,T):
    ks=[k for k in cols if shell_point(S,k,1.,.6)[1]>y0 and k!=('f',0.)][::-1]; e0=shell_point(S,ks[0],1.,.6); rows=[]
    for k in ks: e=shell_point(S,k,1.,.6); rows.append([V3(e[0]*t,e[1],e[2]+crown(e[1])*(1-abs(t)**2.4)) for t in T])
    A('Body',merge(grid(rows),([*rows[-1],shell_point(S,('f',0.),1.,.6)],[(i,i+1,len(T)) for i in range(len(T)-1)])),WHITE,out=(0,y0,-1.),sharp=45,weld=3e-4)
    def D(x,y,up=.004): e=S.side(y,S.belt(y),S.tope); return V3(x,y,S.belt(y)+crown(y)*(1-abs(x/e[0])**2.4)+up)
    return D
def police():
    wb,wr,tr=1.225,.30,.725
    S=Shell(wb,.365,wr,smooth([.22,.40,.60,.80,1.03],[.785,.832,.845,.838,.812]),smooth([.22,.35,.55,.72,.82,.92],[1.86,1.925,1.94,1.91,1.86,1.78]),smooth([.22,.40,.70,1.05],[-1.82,-1.905,-1.905,-1.865]),3.0,4.0,smooth([-1.9,-1.,0,.95,1.5,1.9],[1.035,1.01,.975,.94,.885,.815]),.235)
    xf=(0.,.30,.55,.74,.87,.95,.99) if HI else (0.,.6,.92); an=9 if HI else 5; mids=(.60,.20,-.25,-.60) if HI else (0.,)
    cols=S.cols(xf,an,mids,(-1.64,) if HI else (),[('r',x) for x in xf[::-1]]); mid=.69; F=(0,.10,.27,.5,.58,.80,.93,1.) if HI else (0,.27,.5,.58,.80,1.)
    def paint(c):
        q=(c[2]-mid)/(S.belt(c[1])-mid); side=abs(c[0])>.60 and -1.80<c[1]<1.62
        if c[2]<.335: return DARK
        if side and 0<q<.158: return YEL
        if side and .158<q<.60: return BLUE
        return WHITE
    lower(S,cols,F,mid,paint); T=(-1,-.8,-.45,0,.45,.8,1) if HI else (-1,-.4,.4,1); crown=smooth([.7,1.2,1.6,1.9],[.03,.055,.045,.0]); D=deck(S,cols,crown,.60,T)
    C=Cabin((.782,.610),(1.02,.33),(-1.838,-1.50),.17,.10,S.belt,smooth([.34,0,-.6,-1.2,-1.55],[1.475,1.525,1.55,1.53,1.485]))
    K=((.76,.10),(-.20,-.20),(-.30,-.30),(-.98,-.93),(-1.08,-1.03),(-1.52,-1.28)); fx=(0.,.45,.80,.95) if HI else (0.,.93); rx=(.95,.80,.4,0.) if HI else (.93,0.)
    cc=[('f',x) for x in fx]+[('s',k) for k in (K if HI else (K[0],K[-1]))]+[('r',x) for x in rx]; W=(0.,.07,.5,.90,1.) if HI else (0.,.07,.90,1.)
    def glass(a,b,j):
        if not 1<=j<len(W)-2: return False
        if a[0]=='f' and b[0]=='f': return HI and max(a[1],b[1])<.96 or not HI
        if a[0]=='r' and b[0]=='r': return max(a[1],b[1])<.85 or not HI
        if a[0]=='s' and b[0]=='s': q=sorted((K.index(a[1]),K.index(b[1]))); return q in ([0,1],[2,3],[4,5]) or not HI
        return False
    cabin(C,cc,W,glass,lambda c: BLK if (-.32<c[1]<-.18 or -1.09<c[1]<-.92) and c[2]<C.z(c[1],.9) and abs(c[0])>.55 else WHITE,lambda a,b: GLASS,.030,((.90,.040),(.60,.062)))
    wells(S,.80,.52); A('Body',box((0,0,.27),(1.40,3.0,.06),.0),BLK,'rough')
    hubs={'WheelFL':V3(-tr,wb,wr),'WheelFR':V3(tr,wb,wr),'WheelRL':V3(-tr,-wb,wr),'WheelRR':V3(tr,-wb,wr)}
    for k,h in hubs.items(): wheel(k if HI else 'Body',h,np.sign(h[0]),wr,.19,20 if HI else 10,HI)
    lamp(S,.80,.735,.135,.062,'LightFront',S.front,r=(560,334,128,128),n=14 if HI else 6); lamp(S,.90,.90,.07,.105,'LightRear',S.rear,n=12 if HI else 6)
    x,y,w,h=700,334,300,120; n=7 if HI else 3; pic('Body',grid([[S.front(u,z,-.004) for z in (.40,.55)] for u in np.linspace(.52,-.52,n)]),n,2,(x,y,w,h),out=(0,0,.5),ao=False)
    plates(S,(192,334,356,80),.46,.50); lightbar(1.585,-.10,.56)
    sidepic(S.side,.12,-.76,.435,.655,(0,0,400,110),e=-.0035); sidepic(S.side,.76,.24,.452,.638,(400,0,300,110),e=-.0035)
    n=4; pic('Body',grid([[D(x,y) for y in (1.46,1.18)] for x in np.linspace(.44,-.44,5)]),5,2,(0,0,400,110),col=WHITE,out=(0,1.2,0),ao=False)
    pic('Body',grid([[S.rear(u,z,-.004) for z in (.62,.80)] for u in np.linspace(-.30,.30,3)]),3,2,(700,0,300,110),col=WHITE,out=(0,0,.7),ao=False)
    if HI:
        for s in (-1,1):
            for yy in (.80,-.25,-.93): seam('Body',S,(.30,.45,.62,.78,.88) if yy>-.9 else (.62,.78,.88,.95),True,yy,s)
            for yy in (.0,-.80): p=mir(S.side(yy,.825,-.012),s); A('Body',box(p,(.022,.13,.026),.006),BLK,'semi')
            m=V3(s*.90,.62,1.05); A('Body',loft([[m+V3(a*k,y,b*k) for a,b in rrect(.17,.115,.035,1)] for y,k in ((.05,.55),(.0,1),(-.03,.95))]),BLK,'semi'); A('Body',grid([[m+V3(a,-.032,b) for b in (-.042,.042)] for a in (-.065,.065)]),(.35,.40,.45),'glass',out=m+V3(0,.1,0),ao=False)
            A('Body',tube([m+V3(-s*.03,.01,-.03),V3(s*.77,.64,.97)],.018,5),BLK,'semi')
            lp=[S.front(u*s,.60,-.004) for u in (.80,.88,.94)]; A('Body',sweep(lp,[(-.004,-.014),(.006,-.014),(.006,.014),(-.004,.014)]),AMB,'glass',ao=False)
            A('Body',tube([V3(s*.30,S.front(.36,.36)[1]+.0,.34),V3(s*.30,2.02,.40),V3(s*.30,2.02,.66),V3(s*.30,S.front(.36,.72)[1]-.02,.74)],.021,6),BLK,'semi')
        for z in (.43,.64): A('Body',tube([V3(-.62,1.93,z),V3(-.52,2.02,z),V3(.52,2.02,z),V3(.62,1.93,z)],.021,6),BLK,'semi')
        A('Body',tube([V3(.42,-1.30,1.55),V3(.42,-1.42,2.02)],[.007,.003],4),BLK,'rough'); 
        for q in (-.30,.22): A('Body',box((q,1.0,.985),(.40,.018,.014),.0,rot=rotz(-6)),BLK,'rough')
        A('Body',grid([[S.front(u,z,-.012) for z in (.25,.31)] for u in np.linspace(.7,-.7,5)]),BLK,'semi',out=(0,0,.3))
    return hubs,{},{'ExitR':(1.35,.25,0),'ExitL':(-1.35,.25,0),'HeadlightPoint':(0,1.95,.735),'TailPoint':(0,-1.93,.9),'BeaconPoint':(0,-.10,1.75)}
def ambulance():
    wb,wr,tr=1.45,.34,.80; X0=.78; Yr=-2.48; Z0,Z1=.52,2.05
    S=Shell(wb,.42,wr,smooth([.28,.50,.90,1.2],[.885,.942,.952,.945]),smooth([.28,.45,.70,.90,1.10],[2.36,2.45,2.465,2.42,2.27]),smooth([.28,.5,1.2],[Yr,Yr,Yr]),3.0,14.,smooth([-2.5,1.2,1.7,2.1,2.47],[1.20,1.20,1.17,1.08,.95]),.30)
    xf=(0.,.30,.55,.74,.87,.95,.99) if HI else (0.,.6,.92); an=9 if HI else 5; cols=S.cols(xf,an,(.55,-.2,-.7) if HI else (0.,),(-2.2,) if HI else (),[('R',.94),('R',X0),('R',0.)]); mid=.85; F=(0,.2,.5,.60,.86,1.) if HI else (0,.2,.5,.60,.86,1.)
    hole=lambda a,b: a[0]=='R'==b[0] and max(a[1],b[1])<=X0
    lower(S,cols,F,mid,lambda c: DARK if c[2]<.40 else RED if .2<(c[2]-mid)/(S.belt(c[1])-mid)<.72 and abs(c[0])>.62 and c[1]<2.0 else WHITE,(lambda a,b,j: j>=1 and hole(a,b)) if HI else None)
    T=(-1,-.8,-.45,0,.45,.8,1) if HI else (-1,-.4,.4,1); D=deck(S,cols,smooth([1.3,1.9,2.2,2.47],[.03,.06,.05,0.]),1.35,T)
    C=Cabin((.925,.885),(2.02,1.26),(Yr+.005,Yr+.005),.24,.0,S.belt,smooth([-2.5,1.3,1.6,2.0],[2.20,2.20,2.10,1.9]),.008); w1=(Z1-1.2)/1.0
    K=((1.60,.98),(.62,.62),(.50,.50),(-.55,-.55),(-.65,-.65),(-1.70,-1.70),(-2.40,-2.40)); fx=(0.,.45,.80,.95) if HI else (0.,.93)
    cc=[('f',x) for x in fx]+[('s',k) for k in (K if HI else (K[0],K[1],K[-1]))]+[('R',.90),('R',X0),('R',0.)]; W=(0.,.10,.46,w1,1.)
    def glass(a,b,j):
        if a[0]=='f' and b[0]=='f': return 1<=j<3
        if a[0]=='s' and b[0]=='s': q=sorted((K.index(a[1]),K.index(b[1]))); return (q==[0,1] and 1<=j<3) or (q in ([2,3],[4,5]) and j==2)
        return not HI and hole(a,b) and j==2
    cabin(C,cc,W,glass,lambda c: WHITE,lambda a,b: GLASS if a[0]!='s' or max(a[1][0],b[1][0])>1 else lin(118,140,148),.022,((.965,.055),(.86,.105),(.45,.125)),(lambda a,b,j: hole(a,b) and j<3) if HI else None)
    wells(S,.90,.56); A('Body',box((0,.10,.33),(1.50,3.6,.06),.0),BLK,'rough')
    hubs={'WheelFL':V3(-tr,wb,wr),'WheelFR':V3(tr,wb,wr),'WheelRL':V3(-tr,-wb,wr),'WheelRR':V3(tr,-wb,wr)}
    for k,h in hubs.items(): wheel(k if HI else 'Body',h,np.sign(h[0]),wr,.21,20 if HI else 9,HI)
    lamp(S,.78,.80,.135,.075,'LightFront',S.front,r=(560,334,128,128),n=14 if HI else 6)
    n=7 if HI else 3; pic('Body',grid([[S.front(u,z,-.004) for z in (.52,.70)] for u in np.linspace(.50,-.50,n)]),n,2,(700,334,300,120),out=(0,0,.5),ao=False)
    pic('Body',grid([[S.front(u,z,-.005) for z in (.745,.925)] for u in np.linspace(.54,-.54,n)]),n,2,(0,220,620,110),col=WHITE,out=(0,0,.8),ao=False)
    for s in (-1,1):
        for z in (.93,1.80): c=V3(s*.838,Yr-.010,z); A('Body',box(c,(.085,.03,.22),.008 if HI else 0),(1,1,1),'glass',mat='LightRear',ao=False)
    plates(S,(192,424,356,80),.42,.40); lightbar(2.30,.75,.62)
    U=lambda y,z,e: C.flat(y,z,e)
    sidepic(U,.45,-1.13,1.255,1.535,(0,110,620,110),n=3,e=-.004); sidepic(U,-1.24,-1.56,1.235,1.555,(4,334,172,172),n=2,e=-.004); sidepic(U,-1.66,-2.36,1.30,1.49,(620,110,400,110),n=2,e=-.004)
    if not HI:
        for z in (.53,): A('Body',grid([[V3(x,Yr-.006,q) for q in (.92,1.10)] for x in (-X0,X0)]),RED,out=(0,0,1),ao=False)
        return hubs,{},{}
    # ---- the plain room behind: walls, floor, bench, cabinets, rail, lamp strip
    ya,yb,x1,zf,zc=Yr+.02,.60,.80,.55,2.12; ctr=Vector((0,(ya+yb)/2,1.3)); inw=lambda c: c+(c-ctr); wall=lambda P,Q,R_,S_,col,sw='semi': A('Body',grid([[P,Q],[R_,S_]]),col,sw,out=inw)
    v=lambda x,y,z: V3(x,y,z); ym=(ya+yb)/2
    A('Body',grid([[v(x,y,zf) for x in (-x1,-.40,.40,x1)] for y in np.linspace(ya,yb,4)]),FLOOR,'rough',out=inw); A('Body',grid([[v(x,y,zc) for x in (-x1,0,x1)] for y in np.linspace(ya,yb,4)]),LINER,'semi',out=inw)
    for s in (-1,1): A('Body',grid([[v(s*x1,y,z) for z in (zf,1.3,zc)] for y in np.linspace(ya,yb,4)]),LINER,'semi',out=inw)
    A('Body',grid([[v(x,yb,z) for z in (zf,1.3,zc)] for x in (-x1,0,x1)]),LINER,'semi',out=inw)
    A('Body',merge(*[grid([[v(s*X0,ya-.012,z),v(s*(X0+.03),ya+.05,z)] for z in (Z0,1.3,Z1)]) for s in (-1,1)]),DARK,'semi',out=inw)      # door frame
    A('Body',grid([[v(x,ya-.012,z) for x in (-X0,X0)] for z in (Z0,)]+[[v(x,ya+.05,zf) for x in (-X0,X0)]]),DARK,'semi',out=inw); A('Body',grid([[v(x,ya-.012,Z1) for x in (-X0,X0)],[v(x,ya+.05,zc) for x in (-X0,X0)]]),DARK,'semi',out=inw)
    A('Body',box((.60,-1.0,.78),(.38,2.3,.46),.02),lin(188,194,194),'semi'); A('Body',box((.60,-1.0,1.045),(.40,2.3,.09),.03),lin(38,70,120),'rough'); A('Body',box((.765,-1.0,1.42),(.05,2.2,.34),.02),lin(38,70,120),'rough')
    A('Body',box((-.61,-1.05,.80),(.37,2.6,.50),.015),lin(188,194,194),'semi')
    pic('Body',grid([[v(-x1+.005,y,z) for z in (1.10,2.02)] for y in np.linspace(-2.25,-.05,3)]),3,2,(560,470,460,300),out=lambda c: Vector((-5,c[1],c[2])))
    pic('Body',grid([[v(x,yb-.01,z) for z in (1.05,1.9)] for x in (-.62,.62)]),2,2,(560,470,460,300),out=(0,5,1.4))
    A('Body',tube([v(.28,-2.2,2.09),v(.28,-2.15,2.02),v(.28,.1,2.02),v(.28,.15,2.09)],.013,6),STEEL,'metal'); A('Body',box((-.1,-1.,zc-.012),(.14,1.9,.025),.0),(1,1,1),'paint',ao=False)
    for y in (-1.95,-1.70): A('Body',lathe([(0,.055),(.02,.06),(.42,.06),(.46,.045),(.48,.02),(.52,.018)],10,(-.60,y,1.05),(0,0,1),cap=True),lin(40,120,90),'semi')      # oxygen
    # ---- rear doors
    for s,nm in ((-1,'DoorRearL'),(1,'DoorRearR')):
        a,b=.006,X0-.004; xx=lambda t: s*lerp(a,b,t); yo,yi=Yr-.012,Yr+.030; q=[0,.14,.86,1]; zs=[Z0+.01,.60,.92,1.10,1.40,1.95,Z1-.01]; o=(0,Yr+1,1.2)
        win=lambda i,j: i==1 and j==4; colr=lambda c: RED if .92<c[2]<1.10 else WHITE
        A(nm,grid([[v(xx(t),yo,z) for z in zs] for t in q],skip=win),colr,out=o); A(nm,grid([[v(xx(t),yi,z) for z in zs] for t in q],skip=win),LINER,'semi',out=(0,Yr-1,1.2))
        R_=[v(xx(0),0,zs[0]),v(xx(1),0,zs[0]),v(xx(1),0,zs[-1]),v(xx(0),0,zs[-1])]; A(nm,grid([[p+v(0,y,0) for y in (yo,yi)] for p in R_],cu=True),BLK,'rough',out=(xx(.5),Yr,1.3))
        g=[v(xx(.14),0,1.40),v(xx(.86),0,1.40),v(xx(.86),0,1.95),v(xx(.14),0,1.95)]; A(nm,grid([[p+v(0,y,0) for y in (yo,yi)] for p in g],cu=True),BLK,'rough',out=lambda c: 2*c-Vector((xx(.5),c[1],1.675)))
        for y,oo in ((yo+.012,o),(yi-.012,(0,Yr-1,1.2))): A(nm,grid([[v(xx(t),y,z) for z in (1.40,1.95)] for t in (.14,.86)]),lin(118,140,148) if y<Yr else (.10,.13,.15),'glass',out=oo,ao=False)
        A(nm,box((xx(.09),yo-.018,1.22),(.028,.03,.19),.008),BLK,'semi')
        for z in (.75,1.30,1.95): A(nm,box((s*(b-.03),yo-.006,z),(.07,.016,.035),.0),DARK,'metal')
        xs=(xx(.90),xx(.12)) if s<0 else (xx(.12),xx(.90)); r=(620,110,400,110) if s<0 else (620,220,400,110)
        pic(nm,grid([[v(x,yo-.003,z) for z in (1.135,1.315)] for x in xs]),2,2,r,col=WHITE,out=o,ao=False)
        m=.5*(xs[0]+xs[1]); pic(nm,grid([[v(m+d,yo-.003,z) for z in (.625,.895)] for d in (-.135,.135)]),2,2,(4,334,172,172),col=WHITE,out=o,ao=False)
    # ---- outside details
    A('Body',box((0,Yr-.07,.40),(1.70,.16,.07),.012),DARK,'rough')
    for s in (-1,1):
        for yy,zz in ((1.42,(.88,1.0,1.10)),(.56,(.40,.6,.85,1.0,1.12))): seam('Body',S,zz,True,yy,s)
        for yy in (.56,-.60): a=[mir(C.flat(yy-.005,z,-.003),s) for z in (1.22,1.6,2.05)]; b=[mir(C.flat(yy+.005,z,-.003),s) for z in (1.22,1.6,2.05)]; A('Body',grid(list(zip(a,b))),(.01,.01,.01),'rough',out=(0,yy,1.5),ao=False)
        seam('Body',S,(-.60,.55),False,.47,s); A('Body',box(mir(S.side(.70,1.13,-.012),s),(.022,.14,.03),.006),BLK,'semi'); A('Body',box(mir(S.side(-.48,1.13,-.012),s),(.022,.14,.03),.006),BLK,'semi')
        m=V3(s*1.06,1.52,1.42); A('Body',loft([[m+V3(a*k,y,b*k) for a,b in rrect(.15,.24,.04,1)] for y,k in ((.05,.55),(.0,1),(-.03,.95))]),BLK,'semi'); A('Body',grid([[m+V3(a,-.032,b) for b in (-.095,.095)] for a in (-.055,.055)]),(.35,.40,.45),'glass',out=m+V3(0,.1,0),ao=False); A('Body',tube([m+V3(-s*.03,.01,-.08),V3(s*.90,1.55,1.24)],.016,5),BLK,'semi')
        lp=[S.front(u*s,.66,-.004) for u in (.72,.82,.90)]; A('Body',sweep(lp,[(-.004,-.016),(.006,-.016),(.006,.016),(-.004,.016)]),AMB,'glass',ao=False)
        A('Body',box((s*.75,Yr-.004,2.13),(.10,.03,.05),.006),(1,1,1),'glass',mat='BeaconA' if s<0 else 'BeaconB',ao=False)
    for q in (-.36,.26): A('Body',box((q,1.99,1.215),(.48,.018,.014),.0,rot=rotz(-5)),BLK,'rough')
    A('Body',grid([[S.front(u,z,-.012) for z in (.31,.40)] for u in np.linspace(.75,-.75,5)]),BLK,'semi',out=(0,0,.3))
    hinge={'DoorRearL':(-X0,Yr,1.2),'DoorRearR':(X0,Yr,1.2)}
    return hubs,hinge,{'StretcherPoint':(-.02,-1.35,zf),'RearPoint':(0,Yr-1.6,0),'ExitR':(1.45,1.1,0),'ExitL':(-1.45,1.1,0),'HeadlightPoint':(0,2.5,.80),'TailPoint':(0,Yr-.05,.93),'BeaconPoint':(0,.75,2.45)}
