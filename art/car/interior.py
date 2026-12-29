# cabin, steering wheel and road wheels. Executed inside build.py
XD=.355
add('Body','Trim',*box((0,.10,.226),(1.50,1.62,.022),.006,1),col=CARPET,uv='matte')
add('Body','Trim',*grid([[V3(x,y,z) for y,z in ((.84,.232),(.98,.42),(1.00,.80))] for x in (-.74,0,.74)]),solid=.01,out=(0,2,.2),col=CARPET,uv='matte') # toe board
for s in (-1,1):
    add('Body','Trim',*box((s*.735,.80,.56),(.022,.40,.70),.004,1),col=CARPET,uv='matte')
    add('Body','Rubber',*box((s*XD,.52,.240),(.46,.52,.010),.004,1),col=lin(40,40,42)); add('Body','Rubber',*box((s*XD,-.46,.240),(.46,.22,.010),.004,1),col=lin(40,40,42))
    # inner sill, B pillar trim, door pulls and arm rests
    for y,L in ((.19,.52),(-.62,.34)): 
        x=X(y,.62)-.040; add('Body','Trim',*box((s*x,y,.66),(.055,L,.050),.016,2),col=DASH,uv='grain'); add('Body','Metal',*box((s*(X(y,.8)-.022),y+L*.36,.775),(.016,.085,.018),.006,1),col=CHROME)
    add('Body','Trim',*box((s*.738,-.285,.60),(.05,.11,.74),.012,1),col=lin(120,112,98),uv='grain')
# rear bench
def pad2(o,W_,D,H,ch,rot=None,col=SEAT,**k): return pad('Body',W_,D,H,ch,o,rot=rot,rows=2,cols=3,col=col,groove=.010,puff=.012,**k)
add('Body','Trim',*box((0,-.80,.325),(1.32,.46,.20),.02,1),col=CARPET,uv='matte')
pad2((0,-.835,.405),1.34,.50,.145,5); pad2((0,-1.135,.735),1.28,.62,.115,5,rot=rotz(180)@rotx(70))
for x in (-.40,.40): add('Body','Seat',*box((x,-1.255,1.105),(.26,.085,.150),.030,2,rotx(12)),col=SEAT)
add('Body','Trim',*box((0,-1.44,.968),(1.30,.36,.014),.004,1),col=DASH,uv='matte')
add('Body','Trim',*box((0,-1.22,.62),(1.36,.03,.72),.006,1,rotx(18)),col=CARPET,uv='matte')
# front seats
def fseat(s):
    x=s*XD; add('Body','Trim',*box((x,-.06,.30),(.40,.44,.14),.02,1),col=BLK,uv='grain')
    pad2((x,-.035,.362),.50,.50,.150,3,col=SEAT); pad2((x,-.315,.735),.49,.60,.100,3,rot=rotz(180)@rotx(72))
    for q in (-1,1): # side bolsters in a second tone
        P=[V3(x+q*.215,.16,.490),V3(x+q*.232,.02,.520),V3(x+q*.236,-.14,.530)]; add('Body','Seat',*tube(P,[.024,.036,.030],7),col=SEATL)
        P=[V3(x+q*.215,-.195,.560),V3(x+q*.226,-.255,.72),V3(x+q*.205,-.325,.90),V3(x+q*.165,-.36,1.00)]; add('Body','Seat',*tube(P,[.024,.036,.032,.018],7),col=SEATL)
        add('Body','Metal',*tube([V3(x+q*.055,-.405,1.00),V3(x+q*.055,-.425,1.09)],.006,5),col=CHROME)
    add('Body','Seat',*box((x,-.415,1.130),(.255,.090,.165),.034,2,rotx(10)),col=SEAT)
    # seat back shell and belt
    add('Body','Trim',*box((x,-.352,.72),(.42,.030,.50),.012,1,rotx(18)),col=BLK,uv='grain')
    add('Body','Trim',*sweep([V3(s*.712,-.300,1.12),V3(s*.695,-.29,.90),V3(s*.690,-.27,.55),V3(s*.690,-.22,.30)],rrect(.003,.045,0,0),up=(0,1,0)),col=lin(34,34,36),uv='matte')
fseat(1); fseat(-1)
# console, gear lever, hand brake
V,F_=loft([[V3(x,y,z+h) for x,h in ((-.095,-.12),(-.095,.0),(-.080,.012),(.080,.012),(.095,0),(.095,-.12))] for y,z in ((.86,.62),(.62,.50),(.45,.42),(.10,.38),(-.42,.38))]); add('Body','Trim',V,F_,col=DASH,uv='grain',sharp=50)
g0=V3(0,.40,.425); add('Body','Rubber',*lathe([(0,.045),(.02,.036),(.045,.020),(.06,.012)],10,g0,(0,-.12,1),cap=True),col=RUB); add('Body','Metal',*tube([g0+V3(0,0,.05),g0+V3(0,-.018,.15)],.006,6),col=CHROME); add('Body','Trim',*lathe([(0,.012),(.010,.022),(.030,.024),(.046,.014),(.050,.0002)],10,g0+V3(0,-.017,.14),(0,-.12,1)),col=BLK,uv='gloss')
add('Body','Trim',*tube([V3(.03,-.12,.40),V3(.03,.02,.455),V3(.03,.12,.475)],[.012,.012,.015],7),col=BLK,uv='semi')
for y in (.26,.18): add('Body','Trim',*lathe([(.0,.040),(.004,.040),(.004,.034),(-.004,.032),(-.004,.0002)],12,V3(0 if y>.2 else 0,y,.392),(0,0,1)),col=BLK,uv='semi')
# dashboard: one lofted profile across the car, thicker hood in front of the driver
dx=[-.735,-.70,-.55,-.36,-.16,-.12,.10,.14,.20,.355,.51,.57,.68,.735]; R=[]
for x in dx:
    h=.030*math.exp(-((x-XD)/.17)**4); f=.015*math.exp(-((x-XD)/.17)**4); ye=min(.86,lerp(.90,A0[0],abs(x/.77)**2.2)-.035); z0=.905 
    R.append([V3(x,ye,z0+.012),V3(x,lerp(ye,.54,.55),z0+.020+h*.6),V3(x,.535-f,z0+.014+h),V3(x,.512-f,z0-.004+h),V3(x,.522,z0-.035+h*.2),V3(x,.550,.800),V3(x,.505,.785),V3(x,.500,.765),V3(x,.560,.640),V3(x,.640,.560),V3(x,.80,.555)])
V,F_=grid(R); add('Body','Trim',V,F_,out=(0,.86,.72),col=DASH,uv='grain',sharp=48)
# lighter lower band
add('Body','Trim',*grid([[V3(x,y-.004,z) for y,z in ((.503,.782),(.499,.765),(.529,.703),(.556,.645))] for x in (-.70,-.42,-.17,-.13)]),solid=.004,out=(0,.86,.72),col=BEIGE,uv='grain')
add('Body','Trim',*box((-.43,.505,.700),(.34,.010,.105),.008,1,rotx(-25)),col=lin(150,137,116),uv='grain'); add('Body','Trim',*box((-.43,.490,.742),(.10,.014,.016),.004,1),col=BLK,uv='semi')
def face(o,rot,w,h,r,**k): decal('Body','Trim',o,rot@V3(1,0,0),rot@V3(0,0,1),w,h,r,t=.004,**k)
T=rotx(-14)
# instrument cluster behind the wheel
co=V3(XD,.530,.872); add('Body','Trim',*box(co+V3(0,.012,0),(.285,.030,.105),.018,2,T),col=SATIN,uv='gloss')
def disc(o,R_,r,rc,n=20,**k):
    P=[(math.cos(2*pi*i/n),math.sin(2*pi*i/n)) for i in range(n)]; u0,v0,u1,v1=rc; mu,mv=(u0+u1)/2,(v0+v1)/2
    V=[R_@V3(x*r,0,z*r)+o for x,z in P]+[R_@V3(x*r,.006,z*r)+o for x,z in P]; Fc=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    add('Body','Trim',V,Fc,uvf=[[(mu+x*(u1-u0)/2,mv+z*(v1-v0)/2) for x,z in P]]+[[(mu,mv)]*n]+[[(mu,mv)]*4]*n,ao=False,**k)
for x,r in ((-.052,.048),(.066,.036)):
    o=co+T@V3(x,-.007,0); disc(o,T,r,rect(514,2,252,252)); add('Body','Metal',*lathe([(0,r+.004),(.006,r+.004),(.007,r+.001),(0,r-.002)],20,o,T@V3(0,-1,0)),col=CHROME,ao=False)
# centre stack: screen, vents, knobs
add('Body','Trim',*box((-.015,.503,.862),(.235,.022,.122),.008,1,T),col=SATIN,uv='gloss'); face(V3(-.015,.503,.862)+T@V3(0,-.0125,0),T,.205,.092,rect(512,396,256,112),ao=False)
def vent(x,z,w=.115):
    o=V3(x,.523,z); add('Body','Trim',*box(o,(w,.030,.052),.008,1,T),col=BLK,uv='semi'); add('Body','Trim',*box(o+T@V3(0,-.0155,0),(w-.014,.002,.038),0,1,T),col=(.004,.004,.004),uv='mt')
    for q in (-1,0,1): add('Body','Trim',*box(o+T@V3(0,-.018,q*.011),(w-.014,.006,.0035),0,1,T),col=lin(70,70,74),uv='semi')
vent(-.62,.868); vent(.635,.868,.10); vent(-.235,.868,.12)
for i in range(3): add('Body','Trim',*lathe([(0,.024),(.012,.022),(.020,.019),(.020,.0002)],12,V3(-.075+.075*i,.520,.712),(0,-1,.38)),col=BLK if i!=1 else lin(80,80,86),uv='semi')
# fare meter on the dash centre, facing the driver
mo=V3(.135,.560,.978); MR=rotz(12)@rotx(-8); add('Body','Trim',*box(mo,(.140,.055,.105),.010,2,MR),col=lin(34,36,40),uv='semi'); e=mo+MR@V3(0,-.0285,0); decal('Body','Trim',e,MR@V3(1,0,0),MR@V3(0,0,1),.124,.090,rect(768,0,256,192),t=.004,ao=False); add('Body','Trim',*box(mo+V3(0,.004,-.056),(.07,.05,.02),.005,1),col=BLK,uv='semi')
# little brass bhopu horn on the passenger side of the dash, marigold garland along the windscreen base
h0=V3(-.30,.640,.930); add('Body','Trim',*lathe([(-.004,.045),(.008,.045),(.014,.036)],12,h0,(0,0,1),cap=True),col=lin(92,52,28),uv='gloss')
hd=V3(.92,-.34,.20); hd/=np.linalg.norm(hd); hb0=h0+V3(-.045,.012,.052)
add('Body','Metal',*lathe([(0,.006),(.05,.008),(.085,.014),(.110,.026),(.122,.040),(.125,.041),(.120,.037),(.105,.020),(.08,.006)],14,hb0,hd),col=BRASS); add('Body','Rubber',*lathe([(-.062,.0002),(-.058,.014),(-.036,.024),(-.014,.018),(.0,.008)],10,hb0,hd),col=RUB)
add('Body','Metal',*tube([h0+V3(0,0,.012),h0+V3(0,0,.066)],.006,6),col=BRASS)
P=crom([V3(-.66,.63,.948),V3(-.44,.735,.951),V3(-.16,.790,.955),V3(.14,.800,.956),V3(.44,.735,.951),V3(.66,.63,.948)],11); n=len(P)
gc=[lin(238,132,12),lin(250,186,30)]
for i in range(0,n,2):
    p=P[i]; add('Body','Seat',*lathe([(-.014,.0002),(-.008,.013),(.002,.0165),(.010,.011),(.0135,.0002)],6,p,(0,0,1),a0=i),col=gc[(i//2)%2],sharp=20)
# mirror, visors, pedals, roof lamp
r0=wsp(0,.86)+V3(0,-.03,-.03); add('Body','Trim',*box(r0+V3(0,-.045,-.03),(.225,.022,.062),.010,2,rotx(-8)@rotz(8)),col=BLK,uv='semi'); add('Body','Metal',*box(r0+V3(0.002,-.0575,-.0315),(.208,.003,.050),.0,1,rotx(-8)@rotz(8)),col=(.95,.96,.97),uv='mirror',ao=False); add('Body','Trim',*tube([r0+V3(0,.02,.02),r0+V3(0,-.03,-.02)],.007,6),col=BLK,uv='semi')
for s in (-1,1): add('Body','Trim',*box((s*.33,.02,1.412),(.36,.15,.016),.006,1,rotx(-10)),col=LINER,uv='matte')
for x in (.24,.34,.45): add('Body','Metal',*tube([V3(x,.86,.52),V3(x,.76,.37)],.007,5),col=DARKM); add('Body','Rubber',*box((x,.752,.355),(.055 if x<.4 else .045,.012,.060 if x<.4 else .11),.004,1,rotx(-28)),col=RUB)
# ================================================================ STEERING WHEEL
CA=25; PIV=V3(XD,.345,.835); RS_=rotx(90-CA); AXU=RS_@V3(0,0,1)
hb=lambda *a,**k: add('Handlebar',*a,**k); RW=.182
P=[PIV+RS_@V3(RW*math.cos(a),RW*math.sin(a),0) for a in np.linspace(0,2*pi,26,endpoint=False)]; hb('Trim',*tube(P,.0145,8,closed=True),col=BLK,uv='grain')
V,F_=loft([[PIV+RS_@V3(x*k,y*k*.86-.006,z) for x,y in rrect(.145,.130,.045,3)] for z,k in ((-.055,.62),(-.030,.92),(-.012,1),(.0,.95),(.006,.80))]); hb('Trim',V,F_,col=DASH,uv='semi',sharp=50)
for a,w in ((0,.036),(180,.036),(270,.044)):
    a=math.radians(a); d=V3(math.cos(a),math.sin(a),0); u=V3(-math.sin(a),math.cos(a),0); hb('Trim',*loft([[PIV+RS_@(d*r+u*(k*w/2*sc)+V3(0,0,z)) for k,z in ((-1,-.010+dz),(1,-.010+dz),(.8,.002+dz),(-.8,.002+dz))] for r,sc,dz in ((.055,1.3,-.012),(.115,.9,-.008),(.176,.75,0))]),col=BLK if a>4 else lin(150,152,156),uv='semi')
hb('Metal',*lathe([(0,.020),(.004,.018),(.005,.0002)],14,PIV+RS_@V3(0,-.006,.005),AXU),col=BRASS)
add('Body','Trim',*tube([PIV-AXU*.045,PIV-AXU*.20],[.034,.042],8),col=BLK,uv='grain')
for s in (-1,1): add('Body','Trim',*tube([PIV-AXU*.060+V3(s*.03,0,0),PIV-AXU*.050+V3(s*.10,-.004,.008),PIV-AXU*.046+V3(s*.165,-.008,.014)],[.007,.006,.008],6),col=BLK,uv='semi')
GP={s:PIV+RS_@V3(s*RW*math.cos(.25),RW*math.sin(.25),0) for s in (-1,1)}
# ================================================================ ROAD WHEELS
def wheel(node,hub,s,n=24):
    prof=[(.066,.186),(.080,.205),(.0835,.232),(.080,.258),(.070,.278),(.050,.2875),(.034,.2890),(.029,.2825),(.024,.2893),(.004,.2900),(.0,.2835)]
    prof=prof+[(-h,r) for h,r in prof[-2::-1]]; w=lambda m,VF,**k: add(node,m,VF[0]+hub,VF[1],**k)
    w('Rubber',lathe(prof,n,closed_prof=True),col=RUB,sharp=40)
    K=15
    for q in (-1,1): # shoulder blocks
        for i in range(K):
            a=2*pi*(i+(.5 if q>0 else 0))/K; da=.085; P=[]
            for h,r in ((.046,.2902),(.0765,.2715)): P+=[V3(q*h,r*math.cos(a+e),r*math.sin(a+e)) for e in (-da,da)]
            for h,r in ((.046,.284),(.074,.262)): P+=[V3(q*h,r*math.cos(a+e),r*math.sin(a+e)) for e in (-da*1.1,da*1.1)]
            w('Rubber',(np.array(P),[(0,1,3,2),(0,2,6,4),(1,5,7,3),(0,4,5,1),(2,3,7,6),(4,6,7,5)]),col=RUB,sharp=30)
    b=[(.070,.180),(.073,.188),(.068,.193),(.060,.182),(-.060,.182),(-.070,.192),(-.070,.180),(-.055,.172),(.052,.172)]
    w('Metal',lathe(b,n,closed_prof=True),col=ALLOY,sharp=40)
    # five twin-spoke alloy: polar grid with openings, spokes bow outwards
    m=30; D=[(.058,.181),(.062,.170),(.060,.160),(.056,.118),(.050,.078),(.047,.062),(.047,.036),(.052,.033),(.052,.0002)]
    Gd=[[V3(s*h,r*math.cos(2*pi*(k+(.18 if k%6==1 else -.18 if k%6==0 else 0)*(0))/m),r*math.sin(2*pi*k/m)) for k in range(m)] for h,r in D]
    V,F_=grid(Gd,cv=True,skip=lambda i,j: i in(2,3) and j%6 in (1,3,4,5)); add(node,'Metal',V+hub,F_,solid=.011,out=V3(-s*.4,0,0)+hub,col=ALLOY,sharp=40)
    w('Metal',lathe([(.004,.0002),(.004,.128),(.012,.128),(.012,.060),(.040,.055)],14,ax=(s,0,0)),col=(.42,.42,.42),sharp=40) # brake disc
    w('Trim',lathe([(-.045,.172),(-.040,.0002)],14,ax=(s,0,0)),col=(.01,.01,.01),uv='mt')
    for i in range(5):
        a=2*pi*i/5+.31; w('Metal',lathe([(.046,.0075),(.054,.0075),(.056,.004)],5,V3(0,.0475*math.cos(a),.0475*math.sin(a)),(s,0,0),cap=True),col=CHROME)
    w('Trim',lathe([(.052,.029),(.0555,.027),(.057,.0002)],12,ax=(s,0,0)),col=BLK,uv='semi')
HUBS={'WheelFL':V3(-XT,AF,ZW),'WheelFR':V3(XT,AF,ZW),'WheelRL':V3(-XT,AB,ZW),'WheelRR':V3(XT,AB,ZW)}
for k,h in HUBS.items(): wheel(k,h,-1 if k[-1]=='L' else 1)
