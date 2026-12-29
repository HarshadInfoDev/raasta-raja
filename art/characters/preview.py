"""Quick Cycles look at raw sculpts: preview(meshes, path, cams)."""
import bpy, numpy as np
from mathutils import Vector

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def add(name, v, faces, col):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(x) for x in v], [], [tuple(int(i) for i in f) for f in faces])
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = .6
    me.materials.append(m); return o

def light():
    s = bpy.context.scene
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (.62, .70, .82, 1)
    w.node_tree.nodes['Background'].inputs[1].default_value = .7
    l = bpy.data.lights.new('sun', 'SUN'); l.energy = 3.2; l.angle = .15; l.color = (1, .95, .87)
    o = bpy.data.objects.new('sun', l); o.rotation_euler = (.75, .15, 2.6); s.collection.objects.link(o)

def shoot(path, at, eye, ortho, res, spp=12):
    s = bpy.context.scene
    c = bpy.data.objects.get('cam')
    if not c:
        c = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); s.collection.objects.link(c); s.camera = c
    c.data.type = 'ORTHO'; c.data.ortho_scale = ortho
    c.location = eye; c.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
    s.render.engine = 'CYCLES'; s.cycles.samples = spp; s.cycles.use_denoising = False; s.cycles.max_bounces = 2
    s.view_settings.view_transform = 'Standard'
    s.render.resolution_x, s.render.resolution_y = res; s.render.filepath = path
    bpy.ops.render.render(write_still=True)

def sheet(paths, out, cols):
    ims = []
    for p in paths:
        i = bpy.data.images.load(p); w, h = i.size
        a = np.empty(w * h * 4, np.float32); i.pixels.foreach_get(a); ims.append(a.reshape(h, w, 4)); bpy.data.images.remove(i)
    rows = [np.concatenate(ims[i:i + cols], 1) for i in range(0, len(ims), cols)]
    m = max(r.shape[1] for r in rows)
    rows = [np.pad(r, ((0, 0), (0, m - r.shape[1]), (0, 0))) for r in rows]
    a = np.concatenate(rows[::-1], 0)
    im = bpy.data.images.new('s', a.shape[1], a.shape[0]); im.pixels.foreach_set(a.ravel()); im.filepath_raw = out; im.file_format = 'PNG'; im.save()
