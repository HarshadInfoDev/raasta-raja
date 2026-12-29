"""Tiny binary glTF and PNG writers. Every joint rests with no rotation, which keeps poses easy to reason about."""
import json, struct, zlib
import numpy as np
from anatomy import BONES, NAMES


def ax(v):   # Blender axes -> glTF axes
    v = np.asarray(v, np.float32); return np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1)


def png(path, a):
    a = np.clip(a * 255 + .5, 0, 255).astype(np.uint8); h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], 1).tobytes()
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, {3: 2, 4: 6}[c], 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw, 7)) + ch(b'IEND', b''))


class Glb:
    def __init__(s):
        s.bin = bytearray(); s.views = []; s.acc = []
        s.j = dict(asset=dict(version='2.0', generator='Raasta Raja people builder'), scene=0, scenes=[dict(nodes=[0])], nodes=[], meshes=[], skins=[], animations=[])

    def add(s, a, typ, ct, target=None, mm=False, norm=False):
        while len(s.bin) % 4: s.bin += b'\0'
        v = dict(buffer=0, byteOffset=len(s.bin), byteLength=a.nbytes)
        if target: v['target'] = target
        s.bin += a.tobytes(); s.views.append(v)
        c = dict(bufferView=len(s.views) - 1, componentType=ct, count=len(a), type=typ)
        if norm: c['normalized'] = True
        if mm: c['min'] = np.atleast_2d(a).min(0).tolist() if a.ndim > 1 else [float(a.min())]; c['max'] = np.atleast_2d(a).max(0).tolist() if a.ndim > 1 else [float(a.max())]
        s.acc.append(c); return len(s.acc) - 1

    def rig(s, joints, scale):
        n = s.j['nodes']; n.append(dict(name='Rig', children=[1]))
        P = {k: ax(v * scale) for k, v in joints.items()}
        for i, (name, par) in enumerate(BONES):
            t = P[name] - (P[par] if par else 0)
            n.append(dict(name=name, translation=[float(x) for x in t]))
        for i, (name, par) in enumerate(BONES):
            if par: n[1 + NAMES.index(par)].setdefault('children', []).append(1 + i)
        ib = np.tile(np.eye(4, dtype=np.float32), (len(NAMES), 1, 1))
        for i, k in enumerate(NAMES): ib[i, 3, :3] = -P[k]      # column major
        s.j['skins'].append(dict(joints=list(range(1, 1 + len(NAMES))), skeleton=0, inverseBindMatrices=s.add(ib.reshape(-1, 16), 'MAT4', 5126)))
        s.P = P

    def mesh(s, name, m, skinned=True):
        at = dict(POSITION=s.add(ax(m['v']).astype(np.float32), 'VEC3', 5126, 34962, True), NORMAL=s.add(ax(m['n']).astype(np.float32), 'VEC3', 5126, 34962),
                  TANGENT=s.add(np.concatenate([ax(m['t'][:, :3]), m['t'][:, 3:]], 1).astype(np.float32), 'VEC4', 5126, 34962),
                  TEXCOORD_0=s.add(m['uv'].astype(np.float32), 'VEC2', 5126, 34962), COLOR_0=s.add(m['c'].astype(np.uint8), 'VEC4', 5121, 34962, norm=True))
        if skinned:
            at['JOINTS_0'] = s.add(m['j'].astype(np.uint8), 'VEC4', 5121, 34962); at['WEIGHTS_0'] = s.add(m['w'].astype(np.float32), 'VEC4', 5126, 34962)
        s.j['meshes'].append(dict(name=name, primitives=[dict(attributes=at, indices=s.add(m['i'].astype(np.uint16).ravel(), 'SCALAR', 5123, 34963))]))
        nd = dict(name=name, mesh=len(s.j['meshes']) - 1)
        if skinned: nd['skin'] = 0
        s.j['nodes'].append(nd); k = len(s.j['nodes']) - 1
        if skinned: s.j['nodes'][0]['children'].append(k)
        else: s.j['scenes'][0]['nodes'] = [k]

    def clip(s, name, times, quats, hips):
        """quats: {bone: (T,4) xyzw in Blender axes}, hips (T,3)."""
        ti = s.add(np.asarray(times, np.float32), 'SCALAR', 5126, mm=True); ch, sa = [], []
        def tr(node, pathn, a, typ):
            sa.append(dict(input=ti, output=s.add(a.astype(np.float32), typ, 5126), interpolation='LINEAR')); ch.append(dict(sampler=len(sa) - 1, target=dict(node=node, path=pathn)))
        for b, q in quats.items():
            tr(1 + NAMES.index(b), 'rotation', np.concatenate([ax(q[:, :3]), q[:, 3:]], 1), 'VEC4')
        tr(1, 'translation', ax(hips), 'VEC3')
        s.j['animations'].append(dict(name=name, channels=ch, samplers=sa))

    def save(s, path):
        while len(s.bin) % 4: s.bin += b'\0'
        j = dict(s.j, buffers=[dict(byteLength=len(s.bin))], bufferViews=s.views, accessors=s.acc)
        for k in ('skins', 'animations'):
            if not j[k]: del j[k]
        t = json.dumps(j, separators=(',', ':')).encode(); t += b' ' * (-len(t) % 4)
        open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(t) + len(s.bin)) + struct.pack('<I4s', len(t), b'JSON') + t + struct.pack('<I4s', len(s.bin), b'BIN\0') + bytes(s.bin))
