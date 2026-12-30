"""Renders the exported GLB. usage: render.py <round> [views,comma] [samples]"""
import bpy, sys, os, math
from mathutils import Vector
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.dirname(os.path.dirname(HERE))
rd=sys.argv[1]; views=(sys.argv[2] if len(sys.argv)>2 else 'front,side,rear,cabin').split(','); smp=int(sys.argv[3]) if len(sys.argv)>3 else 48
if "-half" in sys.argv: HALF=1
else: HALF=0
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=ROOT+'/game/assets/vehicles/e_rickshaw.glb')
for m in bpy.data.materials: # multiply COLOR_0 like the game engine does
    if not m.node_tree: continue
    nt=m.node_tree; b=next((n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'),None)
    if not b or any(n.type in ('VERTEX_COLOR','ATTRIBUTE') for n in nt.nodes): continue
    I=b.inputs['Base Color']; x=nt.nodes.new('ShaderNodeMix'); x.data_type='RGBA'; x.blend_type='MULTIPLY'; x.inputs[0].default_value=1
    if I.links: nt.links.new(I.links[0].from_socket,x.inputs[6])
    else: x.inputs[6].default_value=I.default_value
    v=nt.nodes.new('ShaderNodeVertexColor'); v.layer_name='Color' if any('Color' in o.data.color_attributes for o in bpy.data.objects if o.type=='MESH') else 'COLOR_0'; nt.links.new(v.outputs[0],x.inputs[7]); nt.links.new(x.outputs[2],I)
def mat(n,c,r=.9):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=next(q for q in m.node_tree.nodes if q.type=='BSDF_PRINCIPLED'); b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=r; return m
if views!=['card']: bpy.ops.mesh.primitive_plane_add(size=60); bpy.context.object.data.materials.append(mat('gr',(.20,.19,.18)))
else: sc.render.film_transparent=True   # the picture on the vehicle card of the home screen
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; nt=w.node_tree; bg=next(n for n in nt.nodes if n.type=='BACKGROUND')
tc=nt.nodes.new('ShaderNodeTexCoord'); sx=nt.nodes.new('ShaderNodeSeparateXYZ'); cr=nt.nodes.new('ShaderNodeValToRGB'); nt.links.new(tc.outputs['Generated'],sx.inputs[0]); nt.links.new(sx.outputs[2],cr.inputs[0]); nt.links.new(cr.outputs[0],bg.inputs[0])
e=cr.color_ramp.elements; e[0].position=0; e[0].color=(.30,.27,.24,1); e[1].position=1; e[1].color=(.25,.42,.75,1); a=e.new(.02); a.color=(.80,.78,.74,1); a=e.new(.25); a.color=(.55,.66,.85,1); bg.inputs[1].default_value=.9
L=bpy.data.lights.new('sun','SUN'); L.energy=3.6; L.angle=.02; L.color=(1,.94,.85); o=bpy.data.objects.new('sun',L); o.rotation_euler=(math.radians(48),0,math.radians(145)); sc.collection.objects.link(o)
sc.render.engine='CYCLES'; c=sc.cycles; c.device='CPU'; c.samples=smp; c.use_denoising=True; c.max_bounces=6; c.transparent_max_bounces=12
try: c.denoiser='OPENIMAGEDENOISE'
except Exception as x: print(x)
sc.render.resolution_x,sc.render.resolution_y=(640,428) if HALF else (960,640); sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast' if 'AgX - Medium High Contrast' in [i.identifier for i in type(sc.view_settings).bl_rna.properties['look'].enum_items] else 'None'; sc.view_settings.exposure=.25
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); sc.collection.objects.link(co); sc.camera=co
V={'front':((2.35,3.7,1.55),(0,.02,.82),40),'side':((-6.2,.0,1.05),(0,-.02,.86),58),'rear':((-2.5,-3.6,1.65),(0,-.05,.82),40),'cabin':((0.0,.07,1.40),(0,.95,1.02),19),
'fl':((-1.7,3.2,1.0),(-.05,.55,.80),42),'nose':((.75,2.6,.80),(0,.95,.62),50),'pass':((-1.75,.75,1.35),(.05,-.55,.78),30),'dash':((-.02,.30,1.42),(-.03,.85,.98),30),'feet':((0,.25,1.25),(0,.62,.45),24),'top':((1.8,-2.2,3.6),(0,-.1,1.2),45),'wheel':((-1.9,-1.35,.50),(-.4,-1.0,.40),45),'low':((-1.6,-2.9,.35),(0,-1.0,.42),45),'card':((-3.6,6.4,1.75),(0,.0,.80),62),'fwheel':((-1.4,1.9,.45),(0,.95,.38),50)}
for v in views:
    p,t,f=V[v]; co.location=p; co.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler(); cam.lens=f; cam.clip_start=.02
    bar=None
    if v=='side':
        bpy.ops.mesh.primitive_cube_add(size=1,location=(0,1.75,.85)); bar=bpy.context.object; bar.scale=(.05,.05,1.7); bar.data.materials.append(mat('bar',(.8,.1,.1)))
    sc.render.filepath=f'{HERE}/renders/r{rd}_{v}.png'; bpy.ops.render.render(write_still=True)
    if bar: bpy.data.objects.remove(bar)
