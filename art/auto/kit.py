"""Small mesh kit: every part is a Chunk (welded, optionally solidified, normals fixed) that later joins a node mesh."""
import sys, bpy, bmesh, math, numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
V3=lambda *a: np.array(a,float)
def lin(r,g,b):
    f=lambda c:(c/255/12.92 if c/255<=.04045 else ((c/255+.055)/1.055)**2.4); return (f(r),f(g),f(b))
def lerp(a,b,t): return a+(b-a)*t
def sstep(a,b,x):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
CH=[]          # all chunks
class Chunk:
    pass
def add(node,mat,V,F,col=(1,1,1),sharp=35,uv='box',uvf=None,solid=None,out=None,inner=None,wear=1.0,ao=True,weld=1e-5,tag=''):
    """solid: thickness (offset inwards). out: reference point the surface faces away from. inner: (mat,col) of the inside skin.
    uvf: explicit uv per face corner. uv: 'box' | (u0,v0,u1,v1) swatch"""
    bm=bmesh.new(); vs=[bm.verts.new(Vector(p)) for p in V]; ul=bm.loops.layers.uv.new('UVMap'); il=bm.faces.layers.int.new('inner')
    for i,f in enumerate(F):
        if len(set(f))<3: continue
        try: fc=bm.faces.new([vs[k] for k in f])
        except ValueError: continue
        if uvf is not None:
            for l,u in zip(fc.loops,uvf[i]): l[ul].uv=u
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=weld)
    bmesh.ops.dissolve_degenerate(bm,edges=bm.edges[:],dist=1e-6)
    loose=[v for v in bm.verts if not v.link_faces]; bmesh.ops.delete(bm,geom=loose,context='VERTS')
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:]); bm.normal_update()
    if solid is not None or out is not None:
        s=0
        for f in bm.faces:
            c=f.calc_center_median(); s+=f.calc_area()*f.normal.dot(c-Vector(out(c) if callable(out) else out))
        if s<0:
            bmesh.ops.reverse_faces(bm,faces=bm.faces[:]); bm.normal_update()
    if solid is not None:
        faces=bm.faces[:]; verts=bm.verts[:]; border=[e for e in bm.edges if len(e.link_faces)==1]
        bl=[]
        for e in border:
            l=e.link_loops[0]; bl.append((l.vert,l.link_loop_next.vert))
        dup={}
        for v in verts:
            n=Vector((0,0,0)); 
            for f in v.link_faces: n+=f.normal*f.calc_area()**.5
            n.normalize(); m=min([max(.35,n.dot(f.normal)) for f in v.link_faces]+[1])
            dup[v]=bm.verts.new(v.co-n*(solid/m))
        for f in faces:
            g=bm.faces.new([dup[v] for v in reversed(f.verts)]); g[il]=1
        for a,b in bl: 
            try: bm.faces.new([b,a,dup[a],dup[b]])
            except ValueError: pass
        bm.normal_update()
    bm.verts.ensure_lookup_table(); bm.verts.index_update(); bm.faces.index_update()
    c=Chunk(); c.node=node; c.mat=mat; c.col=col; c.inner=inner; c.wear=wear; c.ao=ao; c.tag=tag; fr_=sys._getframe(1)
    while fr_.f_code.co_filename.endswith('kit.py'): fr_=fr_.f_back
    c.line=fr_.f_lineno
    c.V=np.array([v.co[:] for v in bm.verts]); c.N=np.array([v.normal[:] for v in bm.verts])
    c.F=[[v.index for v in f.verts] for f in bm.faces]; c.isin=[f[il] for f in bm.faces]
    c.sharp=set()
    for e in bm.edges:
        if len(e.link_faces)==2 and e.calc_face_angle(0)>math.radians(sharp): c.sharp.add(tuple(sorted((e.verts[0].index,e.verts[1].index))))
        elif len(e.link_faces)!=2: c.sharp.add(tuple(sorted((e.verts[0].index,e.verts[1].index))))
    c.open=sum(1 for e in bm.edges if len(e.link_faces)!=2)
    c.UV=[]
    for f in bm.faces:
        if uvf is not None: c.UV.append([l[ul].uv[:] for l in f.loops]); continue
        n=f.normal; a=max(range(3),key=lambda k:abs(n[k])); m=mat if not (f[il] and inner) else inner[0]
        q=[(l.vert.co[(1,0,0)[a]],l.vert.co[(2,2,1)[a]]) for l in f.loops]
        c.UV.append([uvmap(m,p,uv) for p in q])
    c.tris=sum(len(f)-2 for f in c.F)
    if c.open==0 and solid is None:
        vol=bm.calc_volume(signed=True)
        if vol<0: # flip everything
            c.F=[f[::-1] for f in c.F]; c.UV=[u[::-1] for u in c.UV]; c.N=-c.N
    bm.free(); CH.append(c); return c
TILE={'Paint':.9,'Seat':6.2,'Metal':3.0,'Rubber':3.0,'Glass':1,'LightFront':1,'LightRear':1}
MIR=(0.8809,0.5762)  # smoothest spot of metal_orm
SW={'grain':(.75,.25),'matte':(.25,.25)}
def uvmap(m,p,uv):
    if m=='Trim':
        if uv in ('box','grain'): return (.75+p[0]*.16,.25+(p[1]-.5)*.16*1.0)
        if uv=='matte': return (.25+p[0]*.16,.25+(p[1]-.5)*.16)
        i={'mt':0,'semi':1,'gloss':2}[uv]; return ((959+p[0]*8)/1024,1-(234+i*70+p[1]*8)/1024)
    if uv=='mirror': return MIR
    s=TILE[m]; return (p[0]*s,p[1]*s)
def rect(x,y,w,h,pad=1): return ((x+pad)/1024,1-(y+h-pad)/1024,(x+w-pad)/1024,1-(y+pad)/1024)
# ---- primitives: return (V,F)
def grid(G,cu=False,cv=False,skip=None):
    G=np.asarray(G,float); I,J=G.shape[:2]; F=[]
    for i in range(I if cu else I-1):
        for j in range(J if cv else J-1):
            if skip and skip(i,j): continue
            a=(i%I)*J+j%J; b=((i+1)%I)*J+j%J; c=((i+1)%I)*J+(j+1)%J; d=(i%I)*J+(j+1)%J; F.append((a,b,c,d))
    return G.reshape(-1,3),F
def merge(*VF):
    V=[];F=[];o=0
    for v,f in VF:
        V.append(np.asarray(v,float).reshape(-1,3)); F+= [tuple(k+o for k in q) for q in f]; o+=len(V[-1])
    return np.vstack(V),F
def loft(rings,cap=True,closed=False):
    V,F=grid(rings,cu=closed,cv=True); J=len(rings[0]); I=len(rings)
    if cap and not closed: F=F+[tuple(range(J))[::-1],tuple(range((I-1)*J,I*J))]
    return V,F
def crom(P,n=4,closed=False):
    P=[np.array(p,float) for p in P]; out=[]; m=len(P)
    for i in range(m if closed else m-1):
        g=lambda k:P[k%m] if closed else P[min(max(k,0),m-1)]
        a,b,c,d=g(i-1),g(i),g(i+1),g(i+2)
        for k in range(n):
            t=k/n; out.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3))
    if not closed: out.append(P[-1])
    return np.array(out)
def frames(P,closed=False,up=None):
    P=np.asarray(P,float); n=len(P); T=np.zeros_like(P)
    for i in range(n):
        a=P[(i-1)%n] if closed or i>0 else P[i]; b=P[(i+1)%n] if closed or i<n-1 else P[i]; T[i]=(b-a)/max(np.linalg.norm(b-a),1e-9)
    if up is not None:
        U=[];
        for t in T:
            u=np.array(up,float); u=u-t*(u@t); U.append(u/np.linalg.norm(u))
        return T,np.array(U)
    r=np.array([0,0,1.]) if abs(T[0][2])<.9 else np.array([0,1.,0]); u=r-T[0]*(r@T[0]); u/=np.linalg.norm(u); U=[u]
    for i in range(1,n):
        u=U[-1]-T[i]*(U[-1]@T[i]); U.append(u/np.linalg.norm(u))
    U=np.array(U)
    if closed: # spread twist
        a=U[-1]-T[0]*(U[-1]@T[0]); a/=np.linalg.norm(a); ang=math.atan2(np.cross(U[0],a)@T[0],U[0]@a)
        for i in range(n):
            w=-ang*i/n; U[i]=U[i]*math.cos(w)+np.cross(T[i],U[i])*math.sin(w)
    return T,U
def tube(P,r,n=8,closed=False,cap=True,flat=None,up=None):
    """round tube; flat=(a,b) gives an elliptic section with half sizes a (along up) and b"""
    P=np.asarray(P,float); T,U=frames(P,closed,up); rr=np.broadcast_to(r,(len(P),)) if flat is None else np.ones(len(P)); R=[]
    a,b=flat or (1,1)
    for p,t,u,q in zip(P,T,U,rr):
        w=np.cross(t,u); R.append([p+q*(a*u*math.cos(2*math.pi*k/n)+b*w*math.sin(2*math.pi*k/n)) for k in range(n)])
    return loft(R,cap,closed)
def sweep(P,sec,up=(0,0,1),closed=False,cap=True):
    """section points (side,up) along a path"""
    T,U=frames(P,closed,up); return loft([[p+np.cross(t,u)*s[0]+u*s[1] for s in sec] for p,t,u in zip(np.asarray(P,float),T,U)],cap,closed)
def rrect(w,h,r,n=3):
    if n==0: r=0
    o=[]
    for cx,cy,a0 in ((w/2-r,h/2-r,0),(-w/2+r,h/2-r,90),(-w/2+r,-h/2+r,180),(w/2-r,-h/2+r,270)):
        for k in range(n+1):
            a=math.radians(a0+(90*k/n if n else 45)); o.append((cx+r*math.cos(a),cy+r*math.sin(a)))
    return o
def lathe(prof,n=16,o=(0,0,0),ax=(1,0,0),closed_prof=False,a0=0,cap=False):
    """prof: (h along axis, radius)"""
    ax=np.array(ax,float); ax/=np.linalg.norm(ax); r=np.array([0,0,1.]) if abs(ax[2])<.9 else np.array([0,1.,0]); u=r-ax*(r@ax); u/=np.linalg.norm(u); w=np.cross(ax,u); o=np.array(o,float)
    G=[[o+ax*h+q*(u*math.cos(a0+2*math.pi*k/n)+w*math.sin(a0+2*math.pi*k/n)) for k in range(n)] for h,q in prof]
    V,F=grid(G,cu=closed_prof,cv=True)
    if cap: F=F+[tuple(range(n)),tuple(range((len(prof)-1)*n,len(prof)*n))]
    return V,F
def box(c,s,b=.01,seg=1,rot=None,prof=.5):
    """rounded box; rot is a 3x3 / Matrix"""
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1)
    for v in bm.verts: v.co=Vector((v.co.x*s[0],v.co.y*s[1],v.co.z*s[2]))
    if b>0: bmesh.ops.bevel(bm,geom=bm.edges[:],offset=min(b,min(s)*.49),segments=seg,profile=prof,affect='EDGES')
    bm.verts.index_update(); V=np.array([v.co[:] for v in bm.verts]); F=[tuple(v.index for v in f.verts) for f in bm.faces]; bm.free()
    if rot is not None: V=V@np.array(rot).T
    return V+np.array(c,float),F
def rotx(d): a=math.radians(d); c,s=math.cos(a),math.sin(a); return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def roty(d): a=math.radians(d); c,s=math.cos(a),math.sin(a); return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def rotz(d): a=math.radians(d); c,s=math.cos(a),math.sin(a); return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def decal(node,mat,c,U,W,w,h,r,t=.0,**k):
    """thin rounded-free quad plate with thickness: front quad carries the uv rect, sides reuse the border"""
    c,U,W=np.array(c,float),np.array(U,float),np.array(W,float); U/=np.linalg.norm(U); W/=np.linalg.norm(W); N=np.cross(U,W)
    q=[(-1,-1),(1,-1),(1,1),(-1,1)]; V=[c+U*a*w/2+W*b*h/2 for a,b in q]+[p-N*t for p in [c+U*a*w/2+W*b*h/2 for a,b in q]]
    u0,v0,u1,v1=r; uvq=[(u0,v0),(u1,v0),(u1,v1),(u0,v1)]; F=[(0,1,2,3),(7,6,5,4)]; e=(u0+.003,v0+.003); UV=[uvq,[e]*4]
    for i in range(4): j=(i+1)%4; F.append((j,i,i+4,j+4)); UV.append([e]*4)
    return add(node,mat,V,F,uvf=UV,**k)
def pad(node,W,D,H,chan,o,rot=None,rows=5,cols=3,puff=.012,groove=.010,edge=.035,col=(1,1,1),pipe=None,cross=None,sag=0.0,**k):
    """stitched cushion: W along x, D along y, thickness H up from its flat base. chan=number of channels. cross=list of v (0..1) seams"""
    us=[]; g=[]
    e=[-1,-1+.35*edge/W*2,-1+edge/W*2]; 
    x0,x1=-1+edge/W*2,1-edge/W*2; m=chan*cols
    U=e[:2]+[x0+(x1-x0)*i/m for i in range(m+1)]+[-x for x in e[:2][::-1]]
    vv0,vv1=-1+edge/D*2,1-edge/D*2; Vv=[-1,-1+.35*edge/D*2]+[vv0+(vv1-vv0)*i/rows for i in range(rows+1)]+[1-.35*edge/D*2,1]
    def h(u,v):
        def ed(q,L):
            d=(1-abs(q))*L/2; t=min(d/edge,1); return math.sqrt(max(0,1-(1-t)**2))
        a=ed(u,W)*1.0; b=ed(v,D); base=.30+.70*min(a,b)
        z=H*base
        if a>=1-1e-6 and b>.9:
            s=((u-x0)/(x1-x0)*chan)%1.0; z+=puff*math.sin(math.pi*s)**.7-(groove if min(s,1-s)<1e-3 else 0) if chan>1 else 0
            if cross:
                w=(v+1)/2
                for c_ in cross: z-=groove*1.2*math.exp(-((w-c_)/.035)**2)
        z-=sag*(1-u*u)*(1-v*v)
        return z
    G=[[(u*W/2*(1-.0*abs(v)),v*D/2,h(u,v)) for v in Vv] for u in U]
    V,F=grid(G); I,J=len(U),len(Vv); n=len(V)
    ring=[(i,0) for i in range(I)]+[(I-1,j) for j in range(1,J)]+[(i,J-1) for i in range(I-2,-1,-1)]+[(0,j) for j in range(J-2,0,-1)]
    B=[(G[i][j][0]*.985,G[i][j][1]*.985,0) for i,j in ring]; V=np.vstack([V,B]); m=len(ring)
    for q in range(m):
        a=ring[q][0]*J+ring[q][1]; b=ring[(q+1)%m][0]*J+ring[(q+1)%m][1]; F.append((a,b,n+(q+1)%m,n+q))
    F.append(tuple(range(n,n+m)))
    R=np.eye(3) if rot is None else rot; o=np.array(o,float)
    c=add(node,'Seat',V@R.T+o,F,col=col,sharp=50,**k)
    if pipe:
        P=[(G[i][j][0]*1.002,G[i][j][1]*1.002,H*.30) for i,j in ring][::2]; add(node,'Seat',*tube(np.array(P)@R.T+o,.006,5,closed=True),col=pipe,**k)
    return c
