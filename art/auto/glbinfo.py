import json,struct,sys,numpy as np
d=open(sys.argv[1],'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=d[28+n:]
print([ (m['name'],{k:v for k,v in m.get('pbrMetallicRoughness',{}).items()},m.get('doubleSided'),m.get('alphaMode'),m.get('emissiveFactor')) for m in j['materials']])
print('images',[(i['name'],j['bufferViews'][i['bufferView']]['byteLength']) for i in j['images']])
def acc(i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; t={5126:'f4',5123:'u2',5121:'u1',5125:'u4'}[a['componentType']]; c={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
    x=np.frombuffer(b,t,a['count']*c,v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,c); return x/(65535 if t=='u2' else 255 if t=='u1' else 1) if a.get('normalized') else x
tv=0
for m in j['meshes']:
    for p in m['primitives']:
        P=acc(p['attributes']['POSITION']); N=acc(p['attributes']['NORMAL']); C=acc(p['attributes']['COLOR_0']) if 'COLOR_0' in p['attributes'] else None; tv+=len(P)
        print(m['name'],j['materials'][p['material']]['name'],'v',len(P),'t',j['accessors'][p['indices']]['count']//3,'attr',list(p['attributes']),'colmax',None if C is None else C.max(0).round(3)[:3],'badN',int((abs(np.linalg.norm(N,axis=1)-1)>.01).sum()))
print('verts',tv)
for x in j['nodes']: print({k:(np.round(v,4).tolist() if isinstance(v,list) else v) for k,v in x.items()})
