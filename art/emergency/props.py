"""Stretcher, cone, barrier and broken glass. One plain material with vertex colours each. Run: <blender python> art/emergency/props.py"""
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__)); __name__='props'
exec(open(HERE+'/build.py').read())
OUT=ROOT+'/game/assets/props'; os.makedirs(OUT,exist_ok=True)
ORANGE=lin(226,84,20); WHT=lin(236,236,230); PAD=lin(34,74,132); SHEET=lin(222,228,230); RED=lin(214,38,30)
def prop(name,make):
    CH.clear(); origins,points=make(); shade(CH,(),md=.4,n=24); begin(); tot={}
    obs={}
    for n in dict.fromkeys(c.node for c in CH): obs[n],tot[n]=mesh(n,[c for c in CH if c.node==n],np.array(origins.get(n,(0,0,0)),float),(),'Plain')
    if name=='glass_bits': M['Plain'].node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.06
    for n,o in obs.items():
        if n.startswith('Legs'): o.location=np.array(origins[n])-np.array(origins['Deck']); o.parent=obs['Deck']
    for n,p in points.items(): empty(n,np.array(p)-np.array(origins.get('Deck',(0,0,0))),obs.get('Deck'))
    print(name,tot); save(f'{OUT}/{name}.glb')
def stretcher():
    h=.78; w=.27; L=.96      # deck frame height, half width, half length; the head end looks to +Y (Godot -Z)
    for s in (-1,1):
        A('Deck',tube([(s*w,-L-.12,h+.03),(s*w,-L,h),(s*w,L,h),(s*w,L+.12,h+.03)],.017,6),STEEL)
        for e in (-1,1): A('Deck',tube([(s*w,e*(L+.01),h+.004),(s*w,e*(L+.14),h+.034)],.022,6),RUB)
        A('Deck',tube([(s*(w+.03),-.35,h+.02),(s*(w+.03),-.30,h+.17),(s*(w+.03),.40,h+.17),(s*(w+.03),.45,h+.02)],.010,5),STEEL)
    for y in (-.80,0,.80): A('Deck',box((0,y,h),(w*2,.05,.016),.0),STEEL)
    for y,l in ((-.40,1.08),(.51,.72)): A('Deck',box((0,y,h+.050),(.52,l,.075),.022),PAD)
    A('Deck',box((0,.72,h+.108),(.40,.26,.055),.022),WHT); A('Deck',box((0,-.78,h+.105),(.44,.22,.05),.016),lin(190,48,44))
    for y in (-.42,.18):
        for s in (-1,1): A('Deck',box((s*.268,y,h-.01),(.008,.05,.17),.0),BLK)
    for n,y0,y1 in (('LegsHead',.52,.70),('LegsFoot',-.52,-.70)):
        for s in (-1,1):
            A(n,tube([(s*(w-.02),y0,h-.02),(s*(w-.02),y1,.14)],.014,5),STEEL); A(n,tube([(s*(w-.02),y1,.14),(s*(w-.02),y1+.03,.075)],.012,4),DARK)
            A(n,lathe([(-.016,.045),(-.014,.075),(.014,.075),(.016,.045),(.018,.0002)],10,(s*(w-.02)+s*.0,y1+.03,.075),(s,0,0)),RUB); A(n,lathe([(-.017,.045),(-.018,.0002)],10,(s*(w-.02),y1+.03,.075),(s,0,0)),STEEL)
        A(n,tube([(-w+.02,(y0+y1)/2,.44),(w-.02,(y0+y1)/2,.44)],.010,4),STEEL)
    return {'Deck':(0,0,h),'LegsHead':(0,.52,h-.02),'LegsFoot':(0,-.52,h-.02)},{'Lie':(0,-.02,h+.09),'PushRear':(0,-1.10,h+.03),'PushFront':(0,1.10,h+.03)}
def cone():
    A('Cone',box((0,0,.018),(.38,.38,.036),.012),BLK); P=[(.036,.140),(.055,.128),(.24,.098),(.38,.075),(.47,.060),(.57,.044),(.70,.024),(.70,.0002)]
    VF=lathe(P,14,ax=(0,0,1)); A('Cone',VF,lambda c: WHT if .24<c[2]<.38 or .47<c[2]<.57 else ORANGE,out=(0,0,.3),sharp=50); return {},{}
def barrier():
    for s in (-1,1):
        for e in (-1,1): A('Barrier',tube([(s*.62,e*.27,.02),(s*.62,e*.03,1.0)],.018,5),lin(238,184,30))
        A('Barrier',box((s*.62,0,.30),(.022,.40,.022),.0),lin(238,184,30))
        for e in (-1,1): A('Barrier',box((s*.62,e*.27,.012),(.07,.07,.024),.0),RUB)
    k=8
    for z0,z1 in ((.72,.98),(.40,.58)):
        for e in (-1,1):
            off=lambda z: e*(.03+.24*(1-z)/.98+.024)
            for i in range(k):
                a=lambda t,z: V3(np.clip(-.75+1.5*(t)/k+(z-z0)*.45-.06,-.75,.75),off(z),z); A('Barrier',([a(i if i else -1,z0),a(i+1 if i<k-1 else k+1,z0),a(i+1 if i<k-1 else k+1,z1),a(i if i else -1,z1)],[(0,1,2,3)]),RED if i%2 else WHT,out=(0,0,.5))
        A('Barrier',merge(*[grid([[V3(x,e*(.03+.24*(1-z)/.98+.024),z) for e in (-1,1)] for x in (-.75,.75)]) for z in (z1,)]),WHT,out=(0,0,0))
    return {},{}
def glass():
    r=np.random.default_rng(8)
    for i in range(110):
        R=1.0*r.random()**.75; a=r.random()*2*pi; c=V3(R*math.cos(a),R*math.sin(a),.004+.004*r.random()); s=.010+.030*r.random()**2; t=r.random()*2*pi; m=3+int(r.random()*2)
        V=[c+V3(s*(.6+.6*r.random())*math.cos(t+2*pi*j/m),s*(.6+.6*r.random())*math.sin(t+2*pi*j/m),s*.5*r.random()) for j in range(m)]; g=.55+.45*r.random()
        A('Glass',(V,[tuple(range(m))]),(.62*g,.80*g,.76*g),out=(c[0],c[1],-1),ao=False,weld=1e-6)
    return {},{}
for n,f in (('stretcher',stretcher),('cone',cone),('barrier',barrier),('glass_bits',glass)): prop(n,f)
