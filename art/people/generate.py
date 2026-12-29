"""Stage 1: makes the raw person with MPFB, sets every skeleton to the same rest directions and the wanted height,
and saves plain numpy data. Usage: python3 generate.py <out folder> <id> [...]"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import mpfb
from spec import BY_ID

HERE = os.path.dirname(os.path.abspath(__file__))
REST = os.path.join(HERE, "rest.json")       # shared bone directions, written once from the first person


def mpfb_age(years):      # MPFB: 0.5 is 25 years, 1.0 is 90 years
    return float(np.interp(years, [12, 25, 90], [0.19, 0.5, 1.0]))


def mesh_data(o, bones, bpy):
    dg = bpy.context.evaluated_depsgraph_get()
    for m in o.modifiers: m.show_viewport = False
    dg.update(); e = o.evaluated_get(dg); me = e.to_mesh()
    n = len(me.vertices); v = np.zeros(n * 3); me.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3) @ np.array(o.matrix_world)[:3, :3].T + np.array(o.matrix_world)[:3, 3]
    uvl = me.uv_layers.active
    f = []; uv = []
    for q in me.polygons:
        f.append(list(q.vertices)); uv.append([tuple(uvl.data[i].uv) for i in q.loop_indices] if uvl else [(0, 0)] * len(q.vertices))
    w = np.zeros((n, len(bones))); names = {g.index: bones.index(g.name) for g in o.vertex_groups if g.name in bones}
    for i, q in enumerate(me.vertices):
        for g in q.groups:
            if g.group in names: w[i, names[g.group]] = g.weight
    s = w.sum(1, keepdims=True); w = np.where(s > 0, w / np.maximum(s, 1e-9), 0)
    e.to_mesh_clear()
    return dict(v=v, f=f, uv=uv, w=w)


def texture_of(path_mhmat):
    d = os.path.dirname(path_mhmat); o = {}
    for l in open(path_mhmat, errors="ignore"):
        k = l.split(None, 1)
        if len(k) == 2 and k[0] in ("diffuseTexture", "normalmapTexture"):
            t = os.path.normpath(os.path.join(d, k[1].strip()))
            if os.path.exists(t): o[k[0][:6]] = t
    return o


def material_of(mhclo):
    for l in open(mhclo, errors="ignore"):
        if l.startswith("material "): return texture_of(os.path.join(os.path.dirname(mhclo), l.split(None, 1)[1].strip()))
    return {}


def make(id, out):
    P = BY_ID[id]
    bpy = mpfb.load(); bpy.ops.wm.read_factory_settings(use_empty=True); mpfb.load()
    HS = mpfb.service("services.humanservice", "HumanService"); TS = mpfb.service("services.targetservice", "TargetService")
    body = HS.create_human(macro_detail_dict=dict(gender=1.0 if P["sex"] == "m" else 0.0, age=mpfb_age(P["age"]), muscle=P["muscle"], weight=P["weight"],
                           proportions=0.62, height=0.5, cupsize=0.42, firmness=0.45, race=P["race"]))
    root = os.path.join(mpfb.SRC, "data/targets"); extra = os.path.join(mpfb.ASSETS, "targets")
    for t, k in P["face"].items():
        g, n = t.split("/")
        fs = [f"{root}/{g}/{n}.target.gz"]
        if not os.path.exists(fs[0]): fs = [f"{root}/{g}/{s}-{n}.target.gz" for s in "lr"]
        for f in fs: TS.load_target(body, f, weight=k)
    for t, k in (("nose/mindfront_nose_alar_crease", .5), ("ears/mindfront_ear_details", .8), ("hands/mindfront_hand_fingers_correction", 1.0)):
        TS.load_target(body, f"{extra}/{t}.target", weight=k)
    ## A calm, slightly friendly face.
    for t, k in (("mouthSmileLeft", .24), ("mouthSmileRight", .24), ("eyeSquintLeft", .08), ("eyeSquintRight", .08), ("browInnerUp", .14)):
        TS.load_target(body, f"{extra}/faceunits/{t}.target", weight=k)
    HS.add_builtin_rig(body, "game_engine")
    parts = [("eyes", "eyes", "low-poly", "Eyes"), ("brows", "eyebrows", P["brow"], "Eyebrows"), ("lashes", "eyelashes", "eyelashes01" if P["sex"] == "m" else "eyelashes02", "Eyelashes")]
    if os.path.isdir(os.path.join(mpfb.ASSETS, "hair", P["hair"][0])): parts.append(("hair", "hair", P["hair"][0], "Hair"))
    for w, o in P["wear"]:
        if os.path.isdir(os.path.join(mpfb.ASSETS, "clothes", w)): parts.append((w, "clothes", w, "Clothes"))
    if P.get("beard"): parts.append(("beard", "clothes", "grinsegold_beard_sigmund_wip", "Clothes"))
    objs = {"body": body}; tex = {}
    for name, kind, a, t in parts:
        path = mpfb.asset(kind, a); objs[name] = HS.add_mhclo_asset(path, body, asset_type=t, material_type="GAMEENGINE", subdiv_levels=0)
        tex[name] = material_of(path)
    tex["body"] = texture_of(mpfb.asset("skins", P["skin"]))
    rig = body.parent
    bones = [b.name for b in rig.data.bones]; par = [bones.index(b.parent.name) if b.parent else -1 for b in rig.data.bones]
    M = np.array([np.array(rig.matrix_world @ b.matrix_local) for b in rig.data.bones]); L = [b.length for b in rig.data.bones]
    D = {k: mesh_data(o, bones, bpy) for k, o in objs.items()}
    ## Expression shapes, as offsets of the body in rest pose.
    base = D["body"]["v"].copy(); D["body"]["shapes"] = {}
    for sh, ts in {"blink": ("eyeBlinkLeft", "eyeBlinkRight"), "mouth_open": ("jawOpen",), "smile": ("mouthSmileLeft", "mouthSmileRight")}.items():
        for t in ts: TS.load_target(body, f"{extra}/faceunits/{t}.target", weight=1.0)
        D["body"]["shapes"][sh] = mesh_data(body, bones, bpy)["v"] - base
        for t in ts: TS.load_target(body, f"{extra}/faceunits/{t}.target", weight=0.24 if t.startswith("mouthSmile") else 0.0)
    conform(D, M, bones, par)
    ## Height without hair, feet on the ground.
    b = D["body"]["v"][:13380]; lo = b[:, 2].min(); k = P["height"] / (b[:, 2].max() - lo)
    for d in D.values():
        d["v"] = (d["v"] - [0, 0, lo]) * k
        for s in d.get("shapes", {}): d["shapes"][s] = d["shapes"][s] * k
    M[:, :3, 3] = (M[:, :3, 3] - [0, 0, lo]) * k
    np.save(os.path.join(out, id + ".npy"), dict(D=D, M=M, L=[l * k for l in L], bones=bones, parent=par, tex=tex), allow_pickle=True)
    print("RAW", id, {k: len(d["v"]) for k, d in D.items()}, "head", M[bones.index("head"), 2, 3].round(3))


def conform(D, M, bones, par):
    """Turns every bone to the shared rest direction and moves the meshes with it, so that clips fit everybody."""
    R = M[:, :3, :3].copy()
    if not os.path.exists(REST):      # arms hang at 30 degrees from the body: close to every pose of the game, so cloth folds stay believable
        for s, sg in (("l", 1), ("r", -1)):
            d = R[bones.index("upperarm_" + s)][:, 1]; a = np.arctan2(abs(d[0]), -d[2]) - np.radians(30); c, q = np.cos(a), np.sin(a) * sg; Y = np.array([[c, 0, q], [0, 1, 0], [-q, 0, c]])
            if abs((Y @ d)[0]) > abs(d[0]): Y = Y.T
            for i, b in enumerate(bones):
                if b.endswith("_" + s) and not b.startswith(("clavicle", "thigh", "calf", "foot", "ball")): R[i] = Y @ R[i]
        json.dump({b: R[i].round(6).tolist() for i, b in enumerate(bones)}, open(REST, "w"), indent=0)
    R = M[:, :3, :3]; C = np.array([json.load(open(REST))[b] for b in bones])
    C = np.array([np.linalg.qr(c)[0] * np.sign(np.diag(np.linalg.qr(c)[1])) for c in C])
    N = np.zeros_like(M); T = np.zeros_like(M)
    for i in range(len(bones)):
        r = R[i]; y = r[:, 1]; x = C[i][:, 0] - y * C[i][:, 0].dot(y); x /= np.linalg.norm(x)      # same roll, own direction
        own = np.eye(4); own[:3, :3] = np.stack([x, y, np.cross(x, y)], 1); own[:3, 3] = M[i, :3, 3]
        N[i] = np.eye(4); N[i, :3, :3] = C[i]
        N[i, :3, 3] = M[i, :3, 3] if par[i] < 0 else (T[par[i]] @ np.append(M[i, :3, 3], 1))[:3]
        T[i] = N[i] @ np.linalg.inv(own)
    for d in D.values():
        A = np.einsum("vb,bij->vij", d["w"], T); none = d["w"].sum(1) == 0; A[none] = np.eye(4)
        d["v"] = np.einsum("vij,vj->vi", A, np.c_[d["v"], np.ones(len(d["v"]))])[:, :3]
        for s in d.get("shapes", {}): d["shapes"][s] = np.einsum("vij,vj->vi", A[:, :3, :3], d["shapes"][s])
    M[:] = N


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for i in sys.argv[2:]: make(i, sys.argv[1])
