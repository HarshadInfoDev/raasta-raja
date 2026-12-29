"""Contact sheets without a graphics card: skins the mesh in numpy and paints flat-shaded faces, back to front."""
import numpy as np
from PIL import Image, ImageDraw
from scipy.spatial.transform import Rotation as R

from skel import accessor, read_glb


class Body:
    def __init__(self, rig, path, mesh=0):
        j, b = read_glb(path)
        pr = j["meshes"][mesh]["primitives"][0]
        self.v = accessor(j, b, pr["attributes"]["POSITION"])
        jt = accessor(j, b, pr["attributes"]["JOINTS_0"]).astype(int)
        self.w = accessor(j, b, pr["attributes"]["WEIGHTS_0"])
        names = [j["nodes"][i]["name"] for i in j["skins"][0]["joints"]]
        self.j = np.array([rig.i[n] for n in names])[jt]
        self.f = accessor(j, b, pr["indices"]).astype(int).reshape(-1, 3)
        self.rig = rig

    def skin(self, g, p):
        rig = self.rig
        out = np.zeros_like(self.v)
        for c in range(4):
            k = self.j[:, c]
            turn = R.from_quat(g[k]) * R.from_quat(rig.G[k]).inv()
            out += self.w[:, c:c + 1] * (turn.apply(self.v - rig.P[k]) + p[k])
        return out


def draw(img, box, verts, faces, yaw, scale, foot=0.08, colour=(205, 170, 145), props=()):
    """yaw 0 looks at the front, 90 at the person's left side."""
    x0, y0, w, h = box
    d = ImageDraw.Draw(img)
    q = R.from_euler("y", -yaw, degrees=True)
    v = q.apply(verts)
    tri = v[faces]
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
    keep = n[:, 2] > 0
    tri, n = tri[keep], n[keep]
    sh = 0.35 + 0.65 * np.clip(n @ np.array([0.35, 0.6, 0.72]), 0, 1)
    px = lambda p: (x0 + w / 2 + p[..., 0] * scale, y0 + h * (1 - foot) - p[..., 1] * scale)
    for a, b in props:
        a, b = q.apply(a), q.apply(b)
        d.line([px(a), px(b)], fill=(70, 90, 160), width=2)
    d.line([(x0, y0 + h * (1 - foot)), (x0 + w, y0 + h * (1 - foot))], fill=(120, 120, 120))
    for i in np.argsort(tri[:, :, 2].mean(1)):
        X, Y = px(tri[i])
        d.polygon(list(zip(X, Y)), fill=tuple(int(c * sh[i]) for c in colour))


def sheet(rig, body, clips, path, cols=8, size=(150, 230), yaws=(35, 90), scale=110, props={}):
    """clips: {name: (q, pelvis)}; one row per clip and view."""
    rows = len(clips) * len(yaws)
    img = Image.new("RGB", (cols * size[0], rows * size[1]), (236, 236, 232))
    r = 0
    for name, (q, pel) in clips.items():
        ids = np.linspace(0, len(q) - 1, cols).round().astype(int)
        g, p = rig.fk(q[ids], pel[ids])
        for yaw in yaws:
            for c in range(cols):
                draw(img, (c * size[0], r * size[1], *size), body.skin(g[c], p[c]), body.f, yaw, scale, props=props.get(name, ()))
            ImageDraw.Draw(img).text((4, r * size[1] + 3), f"{name} {len(q) / 30:.2f}s", fill=(20, 20, 20))
            r += 1
    img.save(path)
