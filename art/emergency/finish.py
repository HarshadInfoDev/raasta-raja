# shading, meshes, export. Executed inside build.py
def rays(n):
    q=[]
    for i in range(n): z=math.sqrt((i+.5)/n); a=i*2.399963; r=math.sqrt(1-z*z); q.append((r*math.cos(a),r*math.sin(a),z))
    return q
def shade(chs,wheels,md=.55,n=26):
    """ambient occlusion per vertex; wheels occlude only themselves, because they move"""
    def tree(cs,ground):
        V=[];F=[];o=0
        for c in cs: V+=[Vector(p) for p in c.V]; F+=[[k+o for k in f] for f in c.F]; o+=len(c.V)
        if ground: V+=[Vector(p) for p in ((-9,-9,0),(9,-9,0),(9,9,0),(-9,9,0))]; F.append([o,o+1,o+2,o+3])
        return BVHTree.FromPolygons(V,F)
    q=rays(n); T={w:tree([c for c in chs if c.node==w and c.ao],False) for w in {c.node for c in chs if c.node in wheels}}; main=tree([c for c in chs if c.node not in wheels and c.ao],True)
    for c in chs:
        c.AO=np.ones(len(c.V))
        if not c.ao: continue
        t0=T.get(c.node,main)
        for i,(p,nn) in enumerate(zip(c.V,c.N)):
            nn=Vector(nn)
            if nn.length<.5: continue
            t=nn.orthogonal().normalized(); b=nn.cross(t); o=Vector(p)+nn*.006; h=0
            for x,y,z in q:
                r=t0.ray_cast(o,t*x+b*y+nn*z,md)
                if r[3] is not None: h+=(1-r[3]/md)**.6
            c.AO[i]=1-h/n
DUST=np.array(lin(150,128,98))
def colours(c,wheels):
    ao=.34+.66*np.clip(c.AO,0,1); z=c.V[:,2]; low=np.clip((.60-z)/.45,0,1); w=.5+.25*np.sin(c.V[:,0]*7.1+c.V[:,1]*4.3)+.25*np.sin(c.V[:,1]*9.7+z*11.1); out=[]
    for f in c.F:
        base=np.array(c.colf(c.V[f].mean(0)) if c.colf else c.col,float)
        for v in f: d=.22*low[v]*(.4+.6*w[v]) if c.ao and c.mat=='Body' else 0; d=.12 if c.node in wheels else d; out.append((*np.clip((base*(1-d)+DUST*d)*ao[v],0,1),1.))
    return out
def begin():
    ATLAS.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True); global M
    def img(n,data): i=bpy.data.images.load(f'{HERE}/tex/{n}.png'); i.colorspace_settings.name='Non-Color' if data else 'sRGB'; return i
    M={}
    for n in MATS+('Plain',):
        m=bpy.data.materials.new(n); nt=m.node_tree; b=next(q for q in nt.nodes if q.type=='BSDF_PRINCIPLED'); I=b.inputs; L=nt.links.new; m.use_backface_culling=True; M[n]=m
        if n in('Body','LightFront'):
            t=nt.nodes.new('ShaderNodeTexImage'); t.image=ATLAS[0] if ATLAS else img('atlas_base',False); L(t.outputs[0],I['Base Color'])
            if not ATLAS: ATLAS.append(t.image)
        if n=='Body': t=nt.nodes.new('ShaderNodeTexImage'); t.image=img('atlas_orm',True); s=nt.nodes.new('ShaderNodeSeparateColor'); L(t.outputs[0],s.inputs[0]); L(s.outputs[1],I['Roughness']); L(s.outputs[2],I['Metallic'])
        e=dict(LightFront=((1,1,1),(1,.93,.80),.35,.10),LightRear=((.42,.010,.008),(1,.04,.02),.25,.16),BeaconA=((.01,.05,.55),(.04,.20,1.),.5,.10),BeaconB=((.55,.01,.01),(1.,.05,.03),.5,.10),Plain=((1,1,1),None,0,.55)).get(n)
        if e:
            I['Roughness'].default_value=e[3]; I['Metallic'].default_value=0
            if n!='LightFront': I['Base Color'].default_value=(*e[0],1)
            if e[1]: I['Emission Color'].default_value=(*[k*e[2] for k in e[1]],1); I['Emission Strength'].default_value=1.
ATLAS=[]
def mesh(name,chs,origin,wheels,mats=None):
    use=[]; V=[];F=[];mi=[];UV=[];C=[];S=set();o=0
    for c in chs:
        V+=[tuple(p) for p in c.V-origin]; m=mats or c.mat
        if m not in use: use.append(m)
        for f,u in zip(c.F,c.UV): F.append([k+o for k in f]); UV+=list(u); mi.append(use.index(m))
        C+=colours(c,wheels); S|={(a+o,b+o) for a,b in c.sharp}; o+=len(c.V)
    me=bpy.data.meshes.new(name); me.from_pydata(V,[],F); [me.materials.append(M[m]) for m in use]; me.polygons.foreach_set('material_index',mi); me.polygons.foreach_set('use_smooth',[True]*len(F))
    l=me.uv_layers.new(name='UVMap'); l.data.foreach_set('uv',np.array(UV,float).ravel()); a=me.color_attributes.new('Color','FLOAT_COLOR','CORNER'); a.data.foreach_set('color',np.array(C,float).ravel()); me.color_attributes.active_color=a; me.color_attributes.render_color_index=0
    sh=me.attributes.new('sharp_edge','BOOLEAN','EDGE'); sh.data.foreach_set('value',[tuple(sorted(e.vertices)) in S for e in me.edges]); me.update(); me.validate(); ob=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(ob)
    w=ob.modifiers.new('wn','WEIGHTED_NORMAL'); w.keep_sharp=True; w.weight=60; bpy.context.view_layer.objects.active=ob; ob.select_set(True); bpy.ops.object.modifier_apply(modifier='wn'); ob.select_set(False); ob.location=origin
    ob.data.calc_loop_triangles(); return ob,len(ob.data.loop_triangles)
def empty(n,p,parent=None):
    e=bpy.data.objects.new(n,None); bpy.context.scene.collection.objects.link(e); e.location=p; e.empty_display_size=.1
    if parent: e.parent=parent
    return e
def save(path):
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',export_yup=True,export_apply=False,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_animations=False,export_tangents=False,export_image_format='AUTO'); print('  ',os.path.basename(path),os.path.getsize(path)//1024,'kB',flush=True)
def vehicle(name,make):
    global HI
    out={}
    for HI in (True,False):
        CH.clear(); hubs,origins,points=make(); chs=list(CH); shade(chs,hubs,n=26 if HI else 14); out[HI]=(chs,hubs,origins,points)
    begin(); chs,hubs,origins,points=out[True]; tot={}
    for n in dict.fromkeys(c.node for c in chs):
        ob,tot[n]=mesh(n,[c for c in chs if c.node==n],np.array(hubs.get(n,origins.get(n,(0,0,0))),float),hubs)
        if n in('WheelFL','WheelFR'): p=empty('Steer'+n[5:],hubs[n]); ob.location=(0,0,0); ob.parent=p
    ob,tot['LOD1']=mesh('LOD1',out[False][0],np.zeros(3),hubs)
    for n,p in points.items(): empty(n,p)
    A_=np.vstack([c.V for c in chs]); print(name,tot,'LOD0',sum(v for k,v in tot.items() if k!='LOD1'),'size',(A_.max(0)-A_.min(0)).round(2),'min',A_.min(0).round(2)); save(f'{ROOT}/game/assets/vehicles/{name}.glb')
if __name__=='__main__':
    for n,f in (('police_car',police),('ambulance',ambulance)):
        if len(sys.argv)<2 or n in sys.argv: vehicle(n,f)
