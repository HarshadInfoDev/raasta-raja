"""Cycles look-dev from the exported GLB. render.py <tag> [view ...] [--s=48] [--w=960]"""
import bpy, math, os, sys
from mathutils import Vector
HERE = os.path.dirname(os.path.abspath(__file__))
GLB = os.path.join(HERE, '..', '..', 'game', 'assets', 'vehicles', 'bike.glb')
a = sys.argv[1:]; opt = dict(x[2:].split('=') for x in a if x.startswith('--')); a = [x for x in a if not x.startswith('--')]
tag = a[0]; want = a[1:] or ['front34', 'side', 'rear34', 'rider']
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
sc = bpy.context.scene
for m in bpy.data.materials:                       # multiply COLOR_0 into base colour, as Godot does
    nt = m.node_tree
    if not nt: continue
    b = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if not b or any(n.type in ('VERTEX_COLOR', 'ATTRIBUTE') for n in nt.nodes): continue
    vc = nt.nodes.new('ShaderNodeVertexColor'); vc.layer_name = 'Color'
    mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
    i = b.inputs['Base Color']
    if i.links: nt.links.new(i.links[0].from_socket, mx.inputs[6])
    else: mx.inputs[6].default_value = i.default_value
    nt.links.new(vc.outputs[0], mx.inputs[7]); nt.links.new(mx.outputs[2], i)
if 'steer' in opt:
    o = bpy.data.objects['SteerPivot']; o.rotation_mode = 'XYZ'; o.rotation_euler.rotate_axis('Z', math.radians(float(opt['steer'])))
def mat(c, r=.9):
    m = bpy.data.materials.new('x'); p = m.node_tree.nodes['Principled BSDF']; p.inputs[0].default_value = (*c, 1); p.inputs['Roughness'].default_value = r; return m
bpy.ops.mesh.primitive_plane_add(size=60); bpy.context.object.data.materials.append(mat((.23, .215, .20)))
if opt.get('ref', '1') == '1' and 'side' in want:
    for k in range(17):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(-.45, 1.22, .05 + .1 * k)); o = bpy.context.object; o.scale = (.03, .03, .1)
        o.data.materials.append(mat((.8, .1, .05) if k % 2 else (.85, .85, .85))); o.name = f'ref{k}'
w = bpy.data.worlds.new('w'); sc.world = w; nt = w.node_tree
if nt is None: w.use_nodes = True; nt = w.node_tree
bg = nt.nodes['Background']; tc = nt.nodes.new('ShaderNodeTexCoord'); sp = nt.nodes.new('ShaderNodeSeparateXYZ'); cr = nt.nodes.new('ShaderNodeValToRGB')
nt.links.new(tc.outputs['Generated'], sp.inputs[0]); nt.links.new(sp.outputs[2], cr.inputs[0]); nt.links.new(cr.outputs[0], bg.inputs[0])
e = cr.color_ramp.elements; e[0].position = 0; e[0].color = (.42, .38, .33, 1); e[1].position = .9; e[1].color = (.30, .48, .80, 1)
x = cr.color_ramp.elements.new(.04); x.color = (.95, .88, .78, 1); x = cr.color_ramp.elements.new(.3); x.color = (.62, .74, .92, 1)
bg.inputs[1].default_value = .75
s = bpy.data.lights.new('sun', 'SUN'); s.energy = 3.6; s.angle = .02; s.color = (1, .93, .82); so = bpy.data.objects.new('sun', s); so.rotation_euler = (math.radians(48), math.radians(8), math.radians(float(opt.get('sun', 150)))); sc.collection.objects.link(so)
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = int(opt.get('s', 48)); sc.cycles.use_denoising = True
sc.cycles.max_bounces = 6; sc.cycles.transparent_max_bounces = 6
W = int(opt.get('w', 960)); sc.render.resolution_x = W; sc.render.resolution_y = W * 2 // 3
sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'; sc.view_settings.exposure = .25
V = {  # camera, target, lens
    'front34': ((1.75, 2.05, 1.15), (0, .02, .52), 50), 'front34l': ((-1.75, 2.05, 1.05), (0, .02, .52), 50),
    'side': ((4.3, .10, .85), (0, .10, .68), 62), 'sidel': ((-4.3, 0, .80), (0, 0, .55), 72),
    'rear34': ((-1.75, -2.05, 1.20), (0, -.02, .50), 50), 'rear34r': ((1.75, -2.05, 1.20), (0, -.02, .50), 50),
    'rider': ((0, -.34, 1.48), (0, .46, .74), 21), 'chase': ((0, -3.4, 1.75), (0, 0, .75), 50),
    'eng': ((1.05, .55, .62), (0, .0, .42), 45), 'engl': ((-1.05, .45, .60), (0, -.02, .42), 45),
    'nose': ((.55, 1.35, 1.05), (0, .40, .82), 50), 'cock': ((0, -.16, 1.36), (0, .32, .92), 32), 'tailv': ((-.75, -1.65, 1.0), (0, -.72, .62), 50),
    'top': ((.9, -.3, 1.7), (0, .0, .82), 45), 'front': ((0, 4, .8), (0, 0, .58), 65), 'under': ((1.1, .9, .12), (0, -.1, .3), 40)}
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.clip_start = .02
os.makedirs(os.path.join(HERE, 'renders'), exist_ok=True)
for v in want:
    p, t, l = V[v]; cam.location = p; cam.rotation_euler = (Vector(t) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); cam.data.lens = l
    for o in bpy.data.objects:
        if o.name.startswith('ref'): o.hide_render = v != 'side'
    sc.render.filepath = os.path.join(HERE, 'renders', f'{tag}_{v}.png'); bpy.ops.render.render(write_still=True)
