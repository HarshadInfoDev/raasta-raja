"""Copies finished people into the game: install.py <out folder> <id> [...]. Leaves everybody else's entry and number alone; people on duty stay last."""
import json, os, shutil, sys
G = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "people"); src = sys.argv[1]
new = json.load(open(src + "/people.json")); f = G + "/people.json"; old = json.load(open(f))
for i in sys.argv[2:]:
    old[i] = new[i]; shutil.copy(f"{src}/{i}.glb", G)
    for q in ("albedo", "nr"):
        shutil.copy(f"{src}/{i}_{q}.webp", G); t = f"{G}/{i}_{q}.webp.import"
        if not os.path.exists(t):      # same settings as the others: compressed in video memory, mipmaps
            p = open(f"{G}/m1_driver_{q}.webp.import").read(); open(t, "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + p[p.index("[params]"):])
json.dump(dict(sorted(old.items(), key=lambda q: ("duty" in q[1]))), open(f, "w"), indent=1)
