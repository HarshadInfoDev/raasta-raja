# shading data (AO, dust), materials, objects, export.  Executed inside build.py
rng=np.random.default_rng(3); q=[]
for i in range(44):
    z=math.sqrt((i+.5)/44); a=i*2.399963; r=math.sqrt(1-z*z); q.append((r*math.cos(a),r*math.sin(a),z))
def bvh(chs,ground):
    V=[];F=[];o=0
    for c in chs:
        if c.mat=='Glass': continue
        V+=[Vector(p) for p in c.V]; F+=[[k+o for k in f] for f in c.F]; o+=len(c.V)
    if ground: V+=[Vector(p) for p in ((-9,-9,0),(9,-9,0),(9,9,0),(-9,9,0))]; F.append([o,o+1,o+2,o+3])
    return BVHTree.FromPolygons(V,F)
def ao_of(tree,P,N,md=.50):
    out=np.ones(len(P))
    for i,(p,n) in enumerate(zip(P,N)):
        n=Vector(n); 
        if n.length<.5: continue
        t=n.orthogonal().normalized(); b=n.cross(t); o=Vector(p)+n*.004; h=0
        for x,y,z in q:
            d=t*x+b*y+n*z; r=tree.ray_cast(o,d,md)
            if r[3] is not None: h+=(1-r[3]/md)**.6
        out[i]=1-h/len(q)
    return out
WH=('WheelF','WheelRL','WheelRR')
main=bvh([c for c in CH],True); wt={w:bvh([c for c in CH if c.node==w],False) for w in WH}
for c in CH:
    c.AO=ao_of(wt[c.node] if c.node in WH else main,c.V,c.N) if c.ao else np.ones(len(c.V))
# ---- delete faces nobody can ever see (static occluders only, so moving parts never uncover a hole)
def cull(chs,tree):
    n0=0
    for c in chs:
        if c.mat=='Glass': continue
        keep=[]
        for f in c.F:
            P=[Vector(c.V[k]) for k in f]; cen=sum(P,Vector())/len(P); n=Vector()
            for i in range(1,len(P)-1): n+=(P[i]-P[0]).cross(P[i+1]-P[0])
            if n.length<1e-12: keep.append(False); continue
            n.normalize(); t=n.orthogonal().normalized(); b=n.cross(t); vis=False
            sp=[cen]+[cen.lerp(x,.95) for x in P]
            if len(P)==4: # sample big faces densely: only a thin strip of them may be visible
                nu=min(14,max(4,int(max((P[1]-P[0]).length,(P[2]-P[3]).length)/.022))); nv=min(14,max(4,int(max((P[3]-P[0]).length,(P[2]-P[1]).length)/.022)))
                sp+=[P[0].lerp(P[1],(a+.5)/nu*.98+.01).lerp(P[3].lerp(P[2],(a+.5)/nu*.98+.01),(b_+.5)/nv*.98+.01) for a in range(nu) for b_ in range(nv)]
            else: sp+=[cen.lerp((P[i]+P[i-1])/2,k_) for i in range(len(P)) for k_ in (.5,.93)]
            for p in sp:
                o=p+n*.0006
                for x,y,z in q:
                    if tree.ray_cast(o,t*x+b*y+n*z,4.)[3] is None: vis=True; break
                if vis: break
            keep.append(vis)
        n0+=sum(len(f)-2 for f,k in zip(c.F,keep) if not k)
        c.F=[f for f,k in zip(c.F,keep) if k]; c.UV=[f for f,k in zip(c.UV,keep) if k]; c.isin=[f for f,k in zip(c.isin,keep) if k]
        used=sorted({v for f in c.F for v in f}); mp={v:i for i,v in enumerate(used)}
        c.V=c.V[used]; c.N=c.N[used]; c.AO=c.AO[used]; c.F=[[mp[v] for v in f] for f in c.F]; c.sharp={(mp[a],mp[b]) for a,b in c.sharp if a in mp and b in mp}
        c.tris=sum(len(f)-2 for f in c.F)
    return n0
print('culled',cull([c for c in CH if c.node=='Body'],bvh([c for c in CH if c.node=='Body'],True)),cull([c for c in CH if c.node=='Handlebar'],bvh([c for c in CH if c.node=='Handlebar'],False)),[cull([c for c in CH if c.node==w],wt[w]) for w in WH])
CH=[c for c in CH if len(c.F)]
DUST=np.array(lin(150,128,98))
def wob(P): return .5+.25*np.sin(P[:,0]*7.1+P[:,1]*4.3)*np.cos(P[:,2]*6.7+P[:,1]*3.1)+.25*np.sin(P[:,1]*13.7+P[:,2]*11.1)
def corner_cols(c):
    ao=np.clip(c.AO,0,1); w=wob(c.V); z=c.V[:,2]; up=np.clip(c.N[:,2],0,1); res=[]
    k=.30+.70*ao**1.0; low=np.clip((.62-z)/.45,0,1)
    hz=c.node not in WH
    for f,isin in zip(c.F,c.isin):
        base=np.array(c.inner[1] if (isin and c.inner) else c.col,float)
        for v in f:
            col=base.copy(); d=0.
            if c.mat=='Paint':
                d=.30*low[v]*(.4+.6*w[v]); col=col*np.array([1-.55*d,1-.75*d,1-.9*d])*(1-.10*up[v]*w[v])
            elif c.ao and c.mat in('Seat','Trim','Rubber','Metal'):
                d=(.05+.16*up[v]*w[v]+.24*low[v]*(.3+.7*w[v])) if hz else .04+.10*abs(math.sin(math.atan2(*(c.V[v]-HUBS[c.node])[1:])*2.5+1))*(1 if c.mat=='Rubber' else .6)
                if c.mat=='Metal': d*=.5
                col=col*(1-d)+DUST*d*(1.0 if c.mat!='Metal' else 1.6)
            res.append((*np.clip(col*k[v],0,1),1.))
    return res
HUBS={'WheelF':HUB,'WheelRL':HRL,'WheelRR':HRR}
# ---- scene
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
def img(n,data):
    i=bpy.data.images.load(f'{HERE}/tex/{n}.png'); i.colorspace_settings.name='Non-Color' if data else 'sRGB'; return i
def material(name,factor,base=None,orm=None,nrm=None,rough=.5,metal=0.,alpha=1.,emis=None,ns=1.,coat=0):
    m=bpy.data.materials.new(name)
    try: m.use_nodes=True
    except Exception: pass
    nt=m.node_tree; b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'); L=nt.links.new; I=b.inputs
    I['Base Color'].default_value=(*factor,1); I['Roughness'].default_value=rough; I['Metallic'].default_value=metal
    if base:
        t=nt.nodes.new('ShaderNodeTexImage'); t.image=img(base,False); x=nt.nodes.new('ShaderNodeMix'); x.data_type='RGBA'; x.blend_type='MULTIPLY'; x.inputs[0].default_value=1; x.inputs[7].default_value=(*factor,1)
        L(t.outputs[0],x.inputs[6]); L(x.outputs[2],I['Base Color'])
    if orm:
        t=nt.nodes.new('ShaderNodeTexImage'); t.image=img(orm,True); s=nt.nodes.new('ShaderNodeSeparateColor'); L(t.outputs[0],s.inputs[0]); L(s.outputs[1],I['Roughness'])
        if metal: L(s.outputs[2],I['Metallic'])
        else: I['Metallic'].default_value=0
    if nrm:
        t=nt.nodes.new('ShaderNodeTexImage'); t.image=img(nrm,True); s=nt.nodes.new('ShaderNodeNormalMap'); s.inputs[0].default_value=ns; L(t.outputs[0],s.inputs[1]); L(s.outputs[0],I['Normal'])
    if alpha<1: I['Alpha'].default_value=alpha; m.surface_render_method='BLENDED'
    if emis: I['Emission Color'].default_value=(*emis,1); I['Emission Strength'].default_value=0.
    m.use_backface_culling=alpha==1; return m
PAINT=lin(16,112,62)
M={'Paint':material('Paint',PAINT,'paint_base','paint_orm'),'Rubber':material('Rubber',(1,1,1),None,None,rough=.82),
 'Metal':material('Metal',(1,1,1),'metal_base','metal_orm',metal=1.),'Seat':material('Seat',(1,1,1),'vinyl_base','vinyl_orm','vinyl_nrm',ns=.6),
 'Glass':material('Glass',(.55,.68,.64),rough=.05,alpha=.09),'LightFront':material('LightFront',(1,1,1),'lamp_base',rough=.07,emis=(1,.93,.80)),
 'LightRear':material('LightRear',(.50,.012,.010),rough=.14,emis=(1,.05,.03)),'Trim':material('Trim',(1,1,1),'trim_base','trim_orm')}
def build_mesh(node,origin,rot):
    chs=[c for c in CH if c.node==node]; mats=[]; V=[];F=[];mi=[];UV=[];C=[];S=set();o=0
    for c in chs:
        V+=[tuple(p) for p in (c.V-origin)@rot]; 
        for f,u,i in zip(c.F,c.UV,c.isin):
            m=c.inner[0] if i and c.inner else c.mat
            if m not in mats: mats.append(m)
            mi.append(mats.index(m)); F.append([k+o for k in f]); UV+=list(u)
        C+=corner_cols(c); S|={(a+o,b+o) for a,b in c.sharp}; o+=len(c.V)
    me=bpy.data.meshes.new(node); me.from_pydata(V,[],F); 
    for m in mats: me.materials.append(M[m])
    me.polygons.foreach_set('material_index',mi); me.polygons.foreach_set('use_smooth',[True]*len(F))
    l=me.uv_layers.new(name='UVMap'); l.data.foreach_set('uv',np.array(UV,float).ravel())
    a=me.color_attributes.new('Color','FLOAT_COLOR','CORNER'); a.data.foreach_set('color',np.array(C,float).ravel()); me.color_attributes.active_color=a; me.color_attributes.render_color_index=0
    sh=me.attributes.new('sharp_edge','BOOLEAN','EDGE'); sh.data.foreach_set('value',[tuple(sorted(e.vertices)) in S for e in me.edges])
    me.update(); bad=me.validate(verbose=False); ob=bpy.data.objects.new(node,me); sc.collection.objects.link(ob)
    w=ob.modifiers.new('wn','WEIGHTED_NORMAL'); w.keep_sharp=True; w.weight=60; bpy.context.view_layer.objects.active=ob; ob.select_set(True); bpy.ops.object.modifier_apply(modifier='wn'); ob.select_set(False)
    ob.data.calc_loop_triangles(); return ob,len(ob.data.loop_triangles)
def empty(n,p,parent=None,rot=None):
    e=bpy.data.objects.new(n,None); e.empty_display_size=.06; sc.collection.objects.link(e); e.location=p
    if rot is not None: e.rotation_euler=rot
    if parent: e.parent=parent
    return e
# leak test: nobody in the cabin may see the road through the floor
lk=bvh([c for c in CH if c.node=='Body'],False); leaks=[]
for eye in ((0,.07,1.40),(-.45,.3,1.0),(.45,.3,1.0),(0,-.6,1.2),(.3,.45,.9),(-.3,.45,.9)):
    for x in np.linspace(-.53,.53,54):
        for y in np.linspace(-.48,1.0,75):
            if abs(x)>fhw(y)-.006: continue
            o=Vector(eye); d=Vector((x,y,.325))-o; 
            if lk.ray_cast(o,d.normalized(),d.length+.02)[3] is None: leaks.append((round(float(x),2),round(float(y),2),eye))
print('floor leaks',len(leaks),sorted(set(leaks))[:12])
I3=np.eye(3); tot={}
body,tot['Body']=build_mesh('Body',np.zeros(3),I3)
sp=empty('SteerPivot',PIV,rot=(math.radians(RAKE),0,0))
loc=lambda p: (np.asarray(p)-PIV)@RS
h,tot['Handlebar']=build_mesh('Handlebar',PIV,RS); h.parent=sp
w,tot['WheelF']=build_mesh('WheelF',HUB,RS); w.parent=sp; w.location=loc(HUB)
for n,p in (('WheelRL',HRL),('WheelRR',HRR)): w,tot[n]=build_mesh(n,p,I3); w.location=p
for n,s in (('HandL',-1),('HandR',1)): empty(n,loc(GP[s]),sp)
E_={'SeatDriver':(0,.150,.715),'SeatPassenger':(-.24,-.72,.728),'FootL':(-.17,.50,.342),'FootR':(.19,.55,.352),'HeadlightPoint':tuple(L0+V3(0,.045,0)),'TailPoint':(0,ry(.66)-.03,.66),'MeterPoint':tuple(e+MR@V3(0,-.004,0))}
for n,p in E_.items(): empty(n,p)
print('tris',tot,sum(tot.values()),'open chunks',[(c.node,c.mat,c.tag,c.open) for c in CH if c.open and c.mat!='Glass'],'t',round(time.time()-T0,1))
by={}
for c in CH: by[c.mat]=by.get(c.mat,0)+c.tris
print(by)
if '-v' in sys.argv:
    L={}
    for c in CH: L.setdefault((c.line,c.node[:6],c.mat),[0,0]); L[(c.line,c.node[:6],c.mat)][0]+=c.tris; L[(c.line,c.node[:6],c.mat)][1]+=1
    src=open(HERE+'/build.py').read().split('\n')
    for k,v in sorted(L.items(),key=lambda x:-x[1][0])[:48]: print(v,k,src[k[0]-1].strip()[:100])
os.makedirs(HERE+'/export',exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=HERE+'/export/auto_rickshaw.blend',compress=True)
OUT=ROOT+'/game/assets/vehicles/auto_rickshaw.glb'
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_yup=True,export_apply=False,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_animations=False,export_tangents=False,export_image_format='AUTO')
bpy.ops.export_scene.fbx(filepath=HERE+'/export/auto_rickshaw.fbx',path_mode='COPY',embed_textures=True,axis_forward='-Z',axis_up='Y',use_mesh_modifiers=True,add_leaf_bones=False,bake_anim=False)
print('glb',os.path.getsize(OUT))
