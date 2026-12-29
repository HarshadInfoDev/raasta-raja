"""Puts the clips of clips.py into the finished .glb files again without sculpting anybody anew.
usage: add_clips.py [look ...] [--force]     Meshes and rig are copied byte for byte. Clips that already exist must come out
unchanged, otherwise nothing is written (--force allows a changed clip)."""
import json, os, struct, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import looks as K, glb, clips
OUT = os.path.join(HERE, '../../game/assets/characters')
F4 = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}


def load(path):
    d = open(path, 'rb').read(); n = struct.unpack('<I', d[12:16])[0]; return json.loads(d[20:20 + n]), d[28 + n:]


def tracks(j, raw, a):
    out = []
    for s in a['samplers']:
        for i in (s['input'], s['output']):
            c = j['accessors'][i]; v = j['bufferViews'][c['bufferView']]; out.append(np.frombuffer(raw, np.float32, c['count'] * F4[c['type']], v['byteOffset']))
    return out


for look in [x for x in sys.argv[1:] if not x.startswith('-')] or K.LOOKS:
    path = f'{OUT}/{look}.glb'; j, raw = load(path); old = {a['name']: tracks(j, raw, a) for a in j['animations']}
    first = min(min(s['input'], s['output']) for a in j['animations'] for s in a['samplers'])     # clips are the tail of the file
    assert all(max(s['input'], s['output']) >= first for a in j['animations'] for s in a['samplers'])
    g = glb.Glb(); g.j = dict(j, animations=[]); g.acc = j['accessors'][:first]; g.views = j['bufferViews'][:first]
    for k in ('buffers', 'bufferViews', 'accessors'): g.j.pop(k)
    keep = g.views[-1]['byteOffset'] + g.views[-1]['byteLength']; g.bin = bytearray(raw[:keep])
    b, _ = K.make(look)
    for c in clips.all_clips(b, look): g.clip(*c)
    g.save(path + '.new'); j2, raw2 = load(path + '.new'); new = {a['name']: tracks(j2, raw2, a) for a in j2['animations']}
    same = all(k in new and len(v) == len(new[k]) and all(np.array_equal(x, y) for x, y in zip(v, new[k])) for k, v in old.items())
    assert raw2[:keep] == raw[:keep], 'mesh data moved'
    if not same and '--force' not in sys.argv:
        os.remove(path + '.new'); sys.exit(f'{look}: an existing clip would change, nothing written')
    os.replace(path + '.new', path)
    p = f'{OUT}/people.json'; d = json.load(open(p)); d[look]['seats'] = {k: [round(float(x), 5) for x in glb.ax(np.asarray(v, np.float32))] for k, v in clips.seats(b, look).items()}
    json.dump(d, open(p, 'w'), indent=1, sort_keys=True); print(look, 'clips', len(new), 'old ones unchanged' if same else 'CHANGED')
