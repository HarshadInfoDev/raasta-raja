class_name BuildingKit
extends RefCounted
## Modular buildings of a Gujarat street, made once as prefabs and then stamped along the roads.
## Local space: X right along the front as seen from the street, Y up, +Z out to the street, front wall at z = 0,
## ground at y = 0. `core` is always drawn, `trim` and `leaf` only near the camera.

class Prefab:
	var kind: String
	var w: float
	var d: float
	var h: float
	var setback: float = 0.0
	var core := MeshBuf.new()
	var mid := MeshBuf.new()         ## sun shades, counters, parapets: dropped in the far haze
	var trim := MeshBuf.new()
	var leaf := MeshBuf.new()
	var signs: Array = []            ## [Rect2 in the front plane, z, trade]
	var tint: Color
	var tassels: Array = []          ## [Vector3 from, Vector3 to] garland spots over doors

const FLOOR := 3.1
const DARK := Color(0.10, 0.09, 0.08)
var rng: RandomNumberGenerator
## Colours have their own random numbers. The city people play in was built without any for them (the export had dropped
## the colours, see CONVENTIONS.md), and it must stay where it is.
var tint_rng := RandomNumberGenerator.new()
var pack: CityPack
var p: Prefab
var wall_col: Color
var trim_col: Color
var skin: int

func _init(pk: CityPack, r: RandomNumberGenerator) -> void:
	pack = pk; rng = r; tint_rng.seed = 1960

func _start(kind: String, w: float, d: float) -> void:
	p = Prefab.new(); p.kind = kind; p.w = w; p.d = d
	wall_col = pack.wall_tints[tint_rng.randi() % pack.wall_tints.size()] if pack.wall_tints.size() > 0 else Color.WHITE
	trim_col = pack.trim_tints[tint_rng.randi() % pack.trim_tints.size()] if pack.trim_tints.size() > 0 else Color.GRAY
	p.tint = wall_col
	skin = MeshBuf.PLASTER if rng.randf() < 0.84 else MeshBuf.LIME

func make(kind: String, w: float) -> Prefab:
	match kind:
		"shops_flats": _shops_flats(w)
		"office": _office(w)
		"market": _market(w)
		"pol": _pol(w)
		"flats": _flats(w)
		"house": _house(w)
		"backdrop": _backdrop(w)
		_: push_error("Unknown building kind " + kind); _backdrop(w)
	return p

# ---- parts ----

func _shell(y0: float, y1: float, side_col: Color, side_skin: int, windows: bool = true) -> void:
	var w := p.w; var d := p.d
	if y0 == 0.0: y0 = -0.32         # reach down to the earth behind the pavement
	var b := p.core
	var t := MeshBuf.TILE[side_skin]
	var k := MeshBuf.lay(side_col, side_skin); var lo := MeshBuf.shade(k, 0.72)
	b.quad(Vector3(0, y0, -d), Vector3(0, y0, 0), Vector3(0, y1, 0), Vector3(0, y1, -d), Vector2(0, -y0) / t, Vector2(d, -y0) / t, Vector2(d, -y1) / t, Vector2(0, -y1) / t, lo, k)
	b.quad(Vector3(w, y0, 0), Vector3(w, y0, -d), Vector3(w, y1, -d), Vector3(w, y1, 0), Vector2(0, -y0) / t, Vector2(d, -y0) / t, Vector2(d, -y1) / t, Vector2(0, -y1) / t, lo, k)
	b.quad(Vector3(w, y0, -d), Vector3(0, y0, -d), Vector3(0, y1, -d), Vector3(w, y1, -d), Vector2(0, -y0) / t, Vector2(w, -y0) / t, Vector2(w, -y1) / t, Vector2(0, -y1) / t, lo, k)
	if windows:
		var y := maxf(y0, 0.0) + 1.0
		while y + 1.5 < y1:
			for s in 2:
				var x := -0.02 if s == 0 else w + 0.02
				for z: float in [-d * 0.28, -d * 0.72]:
					if rng.randf() < 0.25: continue
					var a := Vector3(x, y, z - 0.55); var c := Vector3(x, y, z + 0.55)
					if s == 1: var q := a; a = c; c = q
					b.pic(a, c, c + Vector3(0, 1.25, 0), a + Vector3(0, 1.25, 0), MeshBuf.lay(Color.WHITE, MeshBuf.WINDOW))
			y += FLOOR

func _roof(y: float, stair: bool = true) -> void:
	var w := p.w; var d := p.d
	p.h = y
	var rc := MeshBuf.lay(Color(1.05, 1.0, 0.95), MeshBuf.ROOF)
	p.core.quad(Vector3(0, y, 0), Vector3(w, y, 0), Vector3(w, y, -d), Vector3(0, y, -d), Vector2.ZERO, Vector2(w, 0) / 4.0, Vector2(w, -d) / 4.0, Vector2(0, -d) / 4.0, rc, rc)
	var ph := rng.randf_range(0.8, 1.05); var c := wall_col
	## Inner faces cannot be seen from the street, so they are not built.
	for f: Array in [[Vector3(0, y, -0.12), Vector3(w, y + ph, 0), "dblr"], [Vector3(0, y, -d), Vector3(w, y + ph, -d + 0.12), "dfulr"], [Vector3(0, y, -d), Vector3(0.12, y + ph, 0), "drfbu"], [Vector3(w - 0.12, y, -d), Vector3(w, y + ph, 0), "dlfbu"]]:
		p.core.box(f[0], f[1], c, skin, f[2])
	if stair and w > 5.0:
		var x := rng.randf_range(0.4, w - 3.2); var z := -d + 0.4
		p.core.box(Vector3(x, y, z), Vector3(x + 2.7, y + 2.4, z + 3.2), c, skin, "du")
		p.core.box(Vector3(x - 0.2, y + 2.4, z - 0.2), Vector3(x + 2.9, y + 2.55, z + 3.4), Color(1, 0.97, 0.92), MeshBuf.CONCRETE, "u")
		_tank(Vector3(x + 0.8, y + 2.55, z + 1.0))
		if rng.randf() < 0.6: _tank(Vector3(x + 1.95, y + 2.55, z + 1.8))
	else: _tank(Vector3(w * 0.3, y, -d * 0.6))
	if rng.randf() < 0.6: _dish(Vector3(rng.randf_range(0.6, w - 0.6), y + ph, -0.3))
	## Reinforcement bars left standing for the next floor.
	if rng.randf() < 0.45:
		for i in 3:
			var bx := w * (0.1 + 0.4 * i)
			for q in 3: p.trim.tube(Vector3(bx + q * 0.1, y + ph, -0.06), Vector3(bx + q * 0.13, y + ph + rng.randf_range(0.5, 1.0), -0.06), 0.012, 0.012, 3, Color(0.42, 0.26, 0.17), MeshBuf.PLAIN)

func _tank(at: Vector3) -> void:
	var c := Color(0.10, 0.10, 0.11) if rng.randf() < 0.65 else (Color(0.72, 0.74, 0.74) if rng.randf() < 0.6 else Color(0.70, 0.62, 0.24))
	p.core.tube(at, at + Vector3(0, 1.05, 0), 0.52, 0.52, 7, c, MeshBuf.TIN)
	p.core.tube(at + Vector3(0, 1.05, 0), at + Vector3(0, 1.28, 0), 0.52, 0.2, 7, c, MeshBuf.PLAIN)

func _dish(at: Vector3) -> void:
	p.trim.tube(at, at + Vector3(0, 0.5, 0), 0.025, 0.025, 4, Color(0.5, 0.5, 0.5), MeshBuf.PLAIN)
	p.trim.tube(at + Vector3(0, 0.5, 0.0), at + Vector3(0.08, 0.6, 0.16), 0.05, 0.38, 8, Color(0.78, 0.78, 0.76), MeshBuf.PLAIN, true)

func _band(y: float, out: float = 0.08, h: float = 0.16) -> void:
	p.core.box(Vector3(-0.02, y - h, 0.0), Vector3(p.w + 0.02, y, out), Color(1.02, 0.98, 0.92), MeshBuf.CONCRETE, "bulr" if out < 0.2 else "bu")

func _window(x: float, y: float, w: float, h: float, z: float = 0.0, old: bool = false) -> void:
	p.core.pic(Vector3(x, y, z + 0.025), Vector3(x + w, y, z + 0.025), Vector3(x + w, y + h, z + 0.025), Vector3(x, y + h, z + 0.025), MeshBuf.lay(Color.WHITE if not old else Color(1.05, 1.0, 0.95), MeshBuf.OLD_WINDOW if old else MeshBuf.WINDOW))
	if old:
		p.trim.box(Vector3(x - 0.08, y + h, z), Vector3(x + w + 0.08, y + h + 0.12, z + 0.16), Color(0.8, 0.75, 0.7), MeshBuf.WOOD, "b")
	else:
		## Chajja: the thin concrete sun shade over every window.
		p.mid.box(Vector3(x - 0.18, y + h + 0.06, z), Vector3(x + w + 0.18, y + h + 0.13, z + 0.48), Color(0.98, 0.94, 0.88), MeshBuf.CONCRETE, "b")
	p.trim.box(Vector3(x - 0.05, y - 0.07, z), Vector3(x + w + 0.05, y, z + 0.1), Color(0.95, 0.92, 0.86), MeshBuf.CONCRETE, "b")

func _ac(x: float, y: float, z: float = 0.0) -> void:
	p.trim.box(Vector3(x, y, z + 0.08), Vector3(x + 0.8, y + 0.55, z + 0.38), Color(0.84, 0.83, 0.78), MeshBuf.PLAIN)
	p.trim.quad(Vector3(x + 0.05, y + 0.05, z + 0.385), Vector3(x + 0.52, y + 0.05, z + 0.385), Vector3(x + 0.52, y + 0.5, z + 0.385), Vector3(x + 0.05, y + 0.5, z + 0.385), Vector2.ZERO, Vector2(0.3, 0), Vector2(0.3, 0.3), Vector2(0, 0.3), MeshBuf.lay(Color(0.2, 0.2, 0.2), MeshBuf.TIN), MeshBuf.lay(Color(0.25, 0.25, 0.25), MeshBuf.TIN))
	p.trim.box(Vector3(x + 0.7, y - 1.6, z + 0.02), Vector3(x + 0.74, y, z + 0.06), Color(0.7, 0.7, 0.66), MeshBuf.PLAIN, "b")

func _pipe(x: float, y0: float, y1: float) -> void:
	p.trim.tube(Vector3(x, y0, 0.08), Vector3(x, y1, 0.08), 0.055, 0.055, 5, Color(0.42, 0.40, 0.37) if rng.randf() < 0.5 else Color(0.62, 0.42, 0.28), MeshBuf.PLAIN)

func _grille(a: Vector3, b: Vector3, h: float, col: Color, cell: int = 8, per: float = 1.0) -> void:
	## Upright see-through panel from a to b, one atlas cell per `per` metres.
	var l := a.distance_to(b); var n := maxi(1, int(roundf(l / per)))
	var u := Vector2(cell % 4, cell / 4) * 0.25 + Vector2(0.001, 0.001); var s := 0.248
	var k := Color(col.r, col.g, col.b, 0.0)
	for i in n:
		var q := a.lerp(b, float(i) / n); var r := a.lerp(b, float(i + 1) / n); var up := Vector3(0, h, 0)
		p.leaf.quad(q, r, r + up, q + up, u + Vector2(0, s), u + Vector2(s, s), u + Vector2(s, 0), u, k, k)

func _balcony(x0: float, x1: float, y: float, out: float = 1.15) -> void:
	p.core.box(Vector3(x0, y - 0.14, 0), Vector3(x1, y, out), Color(1.0, 0.96, 0.9), MeshBuf.CONCRETE, "b")
	## Door and window at the back, darker because the slab above shades them.
	p.core.pic(Vector3(x0 + 0.3, y, 0.03), Vector3(x0 + 1.2, y, 0.03), Vector3(x0 + 1.2, y + 2.15, 0.03), Vector3(x0 + 0.3, y + 2.15, 0.03), MeshBuf.lay(Color(0.52, 0.40, 0.30), MeshBuf.DOOR))
	if x1 - x0 > 2.6: p.core.pic(Vector3(x0 + 1.5, y + 0.8, 0.03), Vector3(minf(x0 + 2.8, x1 - 0.2), y + 0.8, 0.03), Vector3(minf(x0 + 2.8, x1 - 0.2), y + 2.15, 0.03), Vector3(x0 + 1.5, y + 2.15, 0.03), MeshBuf.lay(Color(0.8, 0.8, 0.8), MeshBuf.WINDOW))
	var style := rng.randi() % 4
	if style == 0:
		p.mid.box(Vector3(x0, y, out - 0.1), Vector3(x1, y + 0.95, out), trim_col.lerp(wall_col, 0.45), skin, "d")
		p.mid.box(Vector3(x0, y, 0), Vector3(x0 + 0.1, y + 0.95, out - 0.1), wall_col, skin, "dbf"); p.mid.box(Vector3(x1 - 0.1, y, 0), Vector3(x1, y + 0.95, out - 0.1), wall_col, skin, "dbf")
	elif style == 1:
		p.mid.box(Vector3(x0, y, out - 0.1), Vector3(x1, y + 0.45, out), wall_col, skin, "d")
		_grille(Vector3(x0, y + 0.45, out - 0.05), Vector3(x1, y + 0.45, out - 0.05), 0.5, trim_col * 0.9)
	else:
		var c := trim_col * 0.8 if style == 2 else Color(0.75, 0.75, 0.72)
		_grille(Vector3(x0, y, out - 0.04), Vector3(x1, y, out - 0.04), 0.98, c); _grille(Vector3(x0 + 0.03, y, 0), Vector3(x0 + 0.03, y, out), 0.98, c); _grille(Vector3(x1 - 0.03, y, out), Vector3(x1 - 0.03, y, 0), 0.98, c)
		p.mid.box(Vector3(x0, y + 0.96, out - 0.07), Vector3(x1, y + 1.01, out - 0.01), c, MeshBuf.PLAIN, "db")
	if rng.randf() < 0.4:
		var u := Vector2(0.751, 0.751)
		var a := Vector3(x0 + 0.1, y + 1.0, out + 0.02); var b := Vector3(minf(x0 + 2.2, x1), y + 1.0, out + 0.02); var dn := Vector3(0, -1.25, 0); var k := Color(0.95, 0.95, 0.95, 0.25); var k0 := Color(0.95, 0.95, 0.95, 0.0)
		p.leaf.quad(a + dn, b + dn, b, a, u + Vector2(0, 0.248), u + Vector2(0.248, 0.248), u + Vector2(0.248, 0), u, k, k0)
	elif rng.randf() < 0.35: _pots(x0 + 0.3, x1 - 0.3, y + 0.0, out - 0.3)
	if rng.randf() < 0.18:       # boxed in with an aluminium window, as many flats do
		p.core.pic(Vector3(x0, y + 0.95, out - 0.02), Vector3(x1, y + 0.95, out - 0.02), Vector3(x1, y + 2.75, out - 0.02), Vector3(x0, y + 2.75, out - 0.02), MeshBuf.lay(Color(0.95, 0.95, 0.95), MeshBuf.WINDOW))

func _pots(x0: float, x1: float, y: float, z: float) -> void:
	var x := x0
	while x < x1:
		p.trim.tube(Vector3(x, y, z), Vector3(x, y + 0.22, z), 0.09, 0.13, 6, Color(0.62, 0.32, 0.20), MeshBuf.PLAIN)
		p.leaf.quad(Vector3(x - 0.3, y + 0.15, z), Vector3(x + 0.3, y + 0.15, z), Vector3(x + 0.3, y + 0.75, z), Vector3(x - 0.3, y + 0.75, z), Vector2(0.251, 0.499), Vector2(0.499, 0.499), Vector2(0.499, 0.251), Vector2(0.251, 0.251), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.3))
		x += rng.randf_range(0.5, 1.4)

func _steps(x0: float, x1: float, y: float, z: float = 0.0) -> void:
	p.mid.box(Vector3(x0, 0, z), Vector3(x1, y, z + 0.35), Color(0.95, 0.9, 0.85), MeshBuf.STONE, "bd")
	if y > 0.25: p.mid.box(Vector3(x0 + 0.1, 0, z + 0.35), Vector3(x1 - 0.1, y * 0.5, z + 0.65), Color(0.9, 0.86, 0.8), MeshBuf.STONE, "bd")

## One shop unit. Opening from the plinth to `top`, sign band above it, all inside x0..x1.
func _shop(x0: float, x1: float, plinth: float, top: float) -> void:
	var b := p.core
	var a := x0 + 0.12; var z := x1 - 0.12
	var trades := ["grocery", "cloth", "medical"]
	var tr: String = trades[rng.randi() % 3]
	var open := rng.randf() < 0.72
	if open:
		var dz := -1.3
		var dk := MeshBuf.lay(Color(0.42, 0.38, 0.33), MeshBuf.PLASTER)
		b.quad(Vector3(a, plinth, dz), Vector3(a, plinth, 0), Vector3(a, top, 0), Vector3(a, top, dz), Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 0.8), Vector2(0, 0.8), MeshBuf.shade(dk, 0.55), dk)
		b.quad(Vector3(z, plinth, 0), Vector3(z, plinth, dz), Vector3(z, top, dz), Vector3(z, top, 0), Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 0.8), Vector2(0, 0.8), MeshBuf.shade(dk, 0.55), dk)
		b.quad(Vector3(a, plinth, 0), Vector3(z, plinth, 0), Vector3(z, plinth, dz), Vector3(a, plinth, dz), Vector2.ZERO, Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5), dk, MeshBuf.shade(dk, 0.6))
		b.quad(Vector3(a, top, dz), Vector3(z, top, dz), Vector3(z, top, 0), Vector3(a, top, 0), Vector2.ZERO, Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5), MeshBuf.shade(dk, 0.7), MeshBuf.shade(dk, 0.7))
		var lay: int = {"grocery": MeshBuf.GROCERY, "cloth": MeshBuf.CLOTH_SHOP, "medical": MeshBuf.MEDICAL}[tr]
		b.pic(Vector3(a, plinth, dz), Vector3(z, plinth, dz), Vector3(z, top, dz), Vector3(a, top, dz), MeshBuf.lay(Color.WHITE, lay))
		## Goods and a counter that spill to the shop line.
		var cw := (z - a) * rng.randf_range(0.4, 0.6)
		p.mid.box(Vector3(a, plinth, -0.55), Vector3(a + cw, plinth + 0.85, -0.1), Color(0.8, 0.75, 0.68), MeshBuf.WOOD if tr != "medical" else MeshBuf.PLAIN, "bd")
		if tr == "grocery": _sacks(a + cw + 0.2, z - 0.1, 0.0, 0.3)
		if tr == "cloth":
			for i in 3: p.trim.box(Vector3(z - 0.35 - i * 0.42, top - 1.35, 0.02), Vector3(z - 0.05 - i * 0.42, top - 0.05, 0.05), Color.from_hsv(rng.randf(), 0.6, 0.65), MeshBuf.CLOTH, "b")
		p.mid.box(Vector3(a, top - 0.32, -0.1), Vector3(z, top, 0.06), Color(0.75, 0.75, 0.72), MeshBuf.SHUTTER, "b")
	else:
		var k := Color.from_hsv([0.55, 0.36, 0.08, 0.0, 0.6][rng.randi() % 5], [0.35, 0.3, 0.25, 0.0, 0.1][rng.randi() % 5], 0.72)
		b.wall(a, z, plinth, top, -0.12, k, MeshBuf.SHUTTER, 0.75)
	for x: float in [x0, z]: b.box(Vector3(x, 0, -0.12), Vector3(x + 0.12, top, 0.0), wall_col, skin, "bd")
	_steps(x0 + 0.05, x1 - 0.05, plinth)
	var sw := x1 - x0 - 0.1; var sh := minf(sw / 4.0, 0.95)
	p.signs.append([Rect2(x0 + 0.05, top + 0.06, sw, sh), 0.14, tr])
	p.mid.box(Vector3(x0 + 0.03, top + 0.04, 0.0), Vector3(x1 - 0.03, top + sh + 0.08, 0.12), Color(0.35, 0.33, 0.30), MeshBuf.PLAIN, "b")
	## Shade over the footpath: tin sheet or faded cloth on thin poles.
	var r := rng.randf()
	if r < 0.65:
		var o := rng.randf_range(1.0, 1.6); var y1 := top + 0.04; var y0 := top - 0.42
		var tin := r < 0.35
		var c1 := Color.from_hsv([0.56, 0.38, 0.0, 0.08][rng.randi() % 4], 0.45 if tin else 0.6, 0.62)
		var n := 1 if tin else maxi(4, int(sw / 0.4))
		for i in n:
			var xa := lerpf(x0 + 0.04, x1 - 0.04, float(i) / n); var xb := lerpf(x0 + 0.04, x1 - 0.04, float(i + 1) / n)
			var c := c1 if i % 2 == 0 else Color(0.82, 0.78, 0.68)
			var layer := MeshBuf.TIN if tin else MeshBuf.CLOTH
			var kk := MeshBuf.lay(c, layer); var t := 1.5
			b.quad(Vector3(xa, y0, o), Vector3(xb, y0, o), Vector3(xb, y1, 0.13), Vector3(xa, y1, 0.13), Vector2(xa, o) / t, Vector2(xb, o) / t, Vector2(xb, 0) / t, Vector2(xa, 0) / t, kk, kk)
			b.quad(Vector3(xb, y0 - 0.01, o), Vector3(xa, y0 - 0.01, o), Vector3(xa, y1 - 0.01, 0.13), Vector3(xb, y1 - 0.01, 0.13), Vector2(xb, o) / t, Vector2(xa, o) / t, Vector2(xa, 0) / t, Vector2(xb, 0) / t, MeshBuf.shade(kk, 0.55), MeshBuf.shade(kk, 0.55))
			if not tin: p.trim.quad(Vector3(xa, y0 - 0.2, o), Vector3(xb, y0 - 0.2, o), Vector3(xb, y0, o), Vector3(xa, y0, o), Vector2(xa, 0.2), Vector2(xb, 0.2), Vector2(xb, 0), Vector2(xa, 0), kk, kk)
		for x: float in [x0 + 0.1, x1 - 0.1]: p.trim.tube(Vector3(x, 0, o - 0.06), Vector3(x, y0 + 0.02, o - 0.06), 0.025, 0.025, 4, Color(0.3, 0.3, 0.3), MeshBuf.PLAIN)
	elif rng.randf() < 0.5: p.tassels.append([Vector3(a, top - 0.03, 0.1), Vector3(z, top - 0.03, 0.1)])

func _sacks(x0: float, x1: float, y: float, z: float) -> void:
	var x := x0
	while x < x1:
		var r := rng.randf_range(0.16, 0.24)
		p.trim.tube(Vector3(x, y, z), Vector3(x, y + rng.randf_range(0.35, 0.6), z), r, r * 0.85, 7, Color(0.72, 0.64, 0.48), MeshBuf.CLOTH, true)
		x += r * 2.2

func _doorway(x: float, w: float, h: float, y: float, old: bool) -> void:
	p.core.pic(Vector3(x, y, 0.03), Vector3(x + w, y, 0.03), Vector3(x + w, y + h, 0.03), Vector3(x, y + h, 0.03), MeshBuf.lay(Color(1, 1, 1) if old else Color(0.55, 0.45, 0.4), MeshBuf.CARVED if old else MeshBuf.DOOR))
	p.trim.box(Vector3(x - 0.1, y + h, 0), Vector3(x + w + 0.1, y + h + 0.14, 0.14), Color(0.85, 0.8, 0.75), MeshBuf.WOOD if old else MeshBuf.CONCRETE, "b")

func _open_front(y0: float, y1: float, x0: float, x1: float, z: float = 0.0, col: Color = wall_col) -> void:
	## Baked occlusion: dark under the slab above, a little dark where the wall meets the floor band.
	if y1 - y0 < 1.6 or x1 - x0 < 0.01: p.core.wall(x0, x1, y0, y1, z, col, skin, 0.80); return
	_shaded(x0, x1, y0, y1 - 0.75, z, col, 0.78, 1.0); _shaded(x0, x1, y1 - 0.75, y1, z, col, 1.0, 0.56)

func _shaded(x0: float, x1: float, y0: float, y1: float, z: float, col: Color, low: float, high: float) -> void:
	var t := MeshBuf.TILE[skin]; var k := MeshBuf.lay(col, skin)
	p.core.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), Vector2(x0, -y0) / t, Vector2(x1, -y0) / t, Vector2(x1, -y1) / t, Vector2(x0, -y1) / t, MeshBuf.shade(k, low), MeshBuf.shade(k, high))

# ---- whole buildings ----

func _shops_flats(w: float) -> void:
	_start("shops_flats", w, rng.randf_range(9.0, 12.0))
	var floors := rng.randi_range(2, 4); var g := 3.9
	var n := maxi(1, int(roundf(w / rng.randf_range(2.9, 3.6))))
	var stair := w > 8.0
	var x0 := 1.5 if stair else 0.0
	if stair:
		n = maxi(1, int(roundf((w - 1.5) / 3.2))); _open_front(0, g, 0, 0.0001); _open_front(2.5, g, 0, 1.5); p.core.wall(0, 1.5, 0, 2.5, -0.9, Color(0.30, 0.27, 0.24), skin); _steps(0.1, 1.4, 0.3, -0.5)
	for i in n: _shop(lerpf(x0, w, float(i) / n), lerpf(x0, w, float(i + 1) / n), 0.32, 2.75)
	_open_front(3.6, g, x0, w)
	_shell(0, g + floors * FLOOR, wall_col.lerp(Color(0.8, 0.77, 0.7), 0.5), MeshBuf.CONCRETE if rng.randf() < 0.4 else skin)
	var bays := maxi(2, int(roundf(w / 3.1)))
	var balc := rng.randi() % bays
	var second := (balc + 2) % bays if bays > 3 else -1
	for f in floors:
		var y := g + f * FLOOR
		_open_front(y, y + FLOOR, 0, w); _band(y)
		for i in bays:
			var a := w * i / bays; var b := w * (i + 1) / bays
			if i == balc or i == second: _balcony(a + 0.1, b - 0.1, y + 0.02)
			else:
				_window(a + (b - a) * 0.5 - 0.75, y + 0.95, 1.5, 1.3)
				if rng.randf() < 0.38: _ac(a + (b - a) * 0.5 - 0.3, y + 0.15)
	_pipe(0.12, 0.3, g + floors * FLOOR); _pipe(w - 0.15, 0.3, g + floors * FLOOR)
	_roof(g + floors * FLOOR)

func _office(w: float) -> void:
	_start("office", w, rng.randf_range(10.0, 13.0))
	var floors := rng.randi_range(3, 4); var g := 3.9
	var n := maxi(2, int(roundf(w / 3.4)))
	for i in n: _shop(w * i / n, w * (i + 1) / n, 0.45, 2.8)
	_open_front(3.6, g, 0, w)
	_shell(0, g + floors * 3.2, wall_col, skin)
	var glass := rng.randf() < 0.5
	for f in floors:
		var y := g + f * 3.2
		if glass:
			_open_front(y, y + 0.9, 0, w); _open_front(y + 2.7, y + 3.2, 0, w)
			for i in n * 2: p.core.pic(Vector3(w * i / n / 2, y + 0.9, 0.0), Vector3(w * (i + 1) / n / 2, y + 0.9, 0.0), Vector3(w * (i + 1) / n / 2, y + 2.7, 0.0), Vector3(w * i / n / 2, y + 2.7, 0.0), MeshBuf.lay(Color(1.0, 1.25, 1.4) if (i + f) % 5 else Color(0.7, 0.9, 1.0), MeshBuf.GLASS if (i * 7 + f * 3) % 4 else MeshBuf.WINDOW))
			for i in n * 2 + 1: p.trim.box(Vector3(w * i / n / 2 - 0.03, y + 0.9, 0), Vector3(w * i / n / 2 + 0.03, y + 2.7, 0.06), Color(0.6, 0.6, 0.58), MeshBuf.PLAIN, "bud")
		else:
			_open_front(y, y + 3.2, 0, w)
			for i in n: _window(w * (i + 0.5) / n - 1.1, y + 1.0, 2.2, 1.35)
		_band(y, 0.35 if glass else 0.12, 0.2)
		## Upstairs tenants hang boards on the slab edge.
		if f < 2:
			for i in n:
				if rng.randf() < 0.45: p.signs.append([Rect2(w * i / n + 0.15, y + 0.12, w / n - 0.3, minf((w / n - 0.3) / 4.0, 0.75)), 0.40 if glass else 0.16, "medical"])
		if rng.randf() < 0.7: _ac(w * (rng.randi() % n + 0.35) / n, y + 0.12)
	_roof(g + floors * 3.2)

func _market(w: float) -> void:
	_start("market", w, rng.randf_range(8.0, 10.0))
	var floors := rng.randi_range(1, 2); var g := 3.75
	var n := maxi(1, int(roundf(w / 2.9)))
	for i in n: _shop(w * i / n, w * (i + 1) / n, 0.3, 2.65)
	_open_front(3.45, g, 0, w)
	_shell(0, g + floors * 3.0, wall_col.lerp(Color(0.72, 0.62, 0.52), 0.4), MeshBuf.BRICK if rng.randf() < 0.3 else skin)
	var old := rng.randf() < 0.5
	for f in floors:
		var y := g + f * 3.0
		_open_front(y, y + 3.0, 0, w); _band(y)
		if f == 0 and rng.randf() < 0.55: _balcony(0.2, w - 0.2, y + 0.02, 0.9)
		else:
			for i in n: _window(w * (i + 0.5) / n - 0.55, y + 0.8, 1.1, 1.5, 0.0, old)
			if rng.randf() < 0.5: _ac(w * 0.5, y + 0.15)
	_pipe(w - 0.15, 0.2, g + floors * 3.0)
	_roof(g + floors * 3.0, rng.randf() < 0.5)

## Old town house: carved timber front on a stone plinth (otlo), upper floors leaning out on brackets.
func _pol(w: float) -> void:
	_start("pol", w, rng.randf_range(8.0, 11.0))
	var floors := rng.randi_range(1, 2); var g := 3.1; var pl := 0.62
	var tim := Color(rng.randf_range(0.85, 1.25), rng.randf_range(0.82, 1.08), rng.randf_range(0.75, 0.95))
	p.core.box(Vector3(0, 0, 0), Vector3(w, pl, 0.62), Color(1, 0.95, 0.9), MeshBuf.STONE, "bd"); _steps(w * 0.5 - 0.6, w * 0.5 + 0.6, 0.32, 0.62)
	_open_front(pl, pl + g, 0, w)
	_shell(0, pl + g + floors * 2.8, wall_col.lerp(Color(0.8, 0.55, 0.42), 0.35), MeshBuf.BRICK if rng.randf() < 0.55 else MeshBuf.LIME)
	_doorway(w * 0.5 - 0.7, 1.4, 2.2, pl, true); p.tassels.append([Vector3(w * 0.5 - 0.8, pl + 2.25, 0.16), Vector3(w * 0.5 + 0.8, pl + 2.25, 0.16)])
	var side := w * 0.5 - 0.7
	if side > 1.3:
		_window(side * 0.5 - 0.5, pl + 0.75, 1.0, 1.35, 0.0, true); _window(w - side * 0.5 - 0.5, pl + 0.75, 1.0, 1.35, 0.0, true)
	for x: float in [0.05, side - 0.2, w - side + 0.05, w - 0.2]:
		p.mid.box(Vector3(x, pl, 0.38), Vector3(x + 0.16, pl + g - 0.25, 0.54), tim, MeshBuf.WOOD, "d")
		p.trim.box(Vector3(x - 0.12, pl + g - 0.5, 0.0), Vector3(x + 0.28, pl + g - 0.25, 0.62), tim * 0.9, MeshBuf.CARVED, "b")
	var out := 0.62
	for f in floors:
		var y := pl + g + f * 2.8
		p.core.box(Vector3(-0.02, y - 0.25, 0), Vector3(w + 0.02, y, out + 0.12), tim, MeshBuf.WOOD, "b")
		## Projecting timber bay with a carved apron, shuttered openings and posts.
		_open_front(y, y + 2.8, 0, w, out, wall_col if f % 2 else wall_col * 0.95)
		var sk := MeshBuf.lay(wall_col, skin)
		p.core.quad(Vector3(0, y, 0), Vector3(0, y, out), Vector3(0, y + 2.8, out), Vector3(0, y + 2.8, 0), Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.9), Vector2(0, 0.9), sk, sk); p.core.quad(Vector3(w, y, out), Vector3(w, y, 0), Vector3(w, y + 2.8, 0), Vector3(w, y + 2.8, out), Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.9), Vector2(0, 0.9), sk, sk)
		var n := maxi(2, int(roundf(w / 1.5)))
		for i in n:
			var a := w * i / n; var b := w * (i + 1) / n
			p.core.pic(Vector3(a + 0.08, y + 0.04, out + 0.04), Vector3(b - 0.08, y + 0.04, out + 0.04), Vector3(b - 0.08, y + 0.72, out + 0.04), Vector3(a + 0.08, y + 0.72, out + 0.04), MeshBuf.lay(tim, MeshBuf.CARVED), Rect2(0, 0.05, 1, 0.42))
			_window(a + 0.16, y + 0.78, b - a - 0.32, 1.5, out, true)
			p.trim.box(Vector3(a - 0.05, y, out), Vector3(a + 0.06, y + 2.5, out + 0.1), tim * 0.85, MeshBuf.WOOD, "bd")
	var top := pl + g + floors * 2.8
	## Sloping tin or tile eave.
	var ek := MeshBuf.lay(Color(0.70, 0.42, 0.30) if rng.randf() < 0.6 else Color(0.62, 0.64, 0.62), MeshBuf.TIN)
	p.core.quad(Vector3(-0.1, top - 0.2, out + 0.75), Vector3(w + 0.1, top - 0.2, out + 0.75), Vector3(w + 0.1, top + 0.3, 0.0), Vector3(-0.1, top + 0.3, 0.0), Vector2(0, 0.8), Vector2(w / 1.5, 0.8), Vector2(w / 1.5, 0), Vector2.ZERO, ek, ek)
	p.core.quad(Vector3(w + 0.1, top - 0.21, out + 0.75), Vector3(-0.1, top - 0.21, out + 0.75), Vector3(-0.1, top + 0.29, 0.0), Vector3(w + 0.1, top + 0.29, 0.0), Vector2(w / 1.5, 0.8), Vector2(0, 0.8), Vector2.ZERO, Vector2(w / 1.5, 0), MeshBuf.shade(ek, 0.5), MeshBuf.shade(ek, 0.5))
	_roof(top + 0.02, rng.randf() < 0.4)

func _gate_wall(w: float, z: float) -> void:
	## Compound wall with a steel gate; the building stands `setback` behind it.
	var g0 := w * rng.randf_range(0.25, 0.5); var g1 := g0 + 2.8; var h := 1.45
	var c := wall_col.lerp(Color(0.8, 0.74, 0.62), 0.5)
	var sk := MeshBuf.POSTERS if rng.randf() < 0.22 else skin
	for r: Array in [[0.0, g0], [g1, w]]:
		if r[1] - r[0] < 0.3: continue
		p.core.box(Vector3(r[0], 0, z - 0.18), Vector3(r[1], h, z), c, sk, "d")
		p.core.box(Vector3(r[0] - 0.04, h, z - 0.24), Vector3(r[1] + 0.04, h + 0.08, z + 0.06), Color(0.95, 0.92, 0.85), MeshBuf.CONCRETE, "d")
	for x: float in [g0 - 0.3, g1]: p.core.box(Vector3(x, 0, z - 0.3), Vector3(x + 0.3, h + 0.5, z + 0.06), c, skin, "d")
	var gc := trim_col * 0.8
	p.core.pic(Vector3(g0, 0.1, z - 0.1), Vector3(g1, 0.1, z - 0.1), Vector3(g1, 1.75, z - 0.1), Vector3(g0, 1.75, z - 0.1), MeshBuf.lay(gc, MeshBuf.DOOR))
	if rng.randf() < 0.6:        # bougainvillea over the wall
		for i in 5:
			var x := rng.randf_range(0.5, w - 0.5); var s := rng.randf_range(0.7, 1.2); var cell := 4 if i < 3 else 5
			var u := Vector2(cell % 4, cell / 4) * 0.25 + Vector2(0.002, 0.002)
			p.leaf.quad(Vector3(x - s, h - 0.6, z + 0.12), Vector3(x + s, h - 0.6, z + 0.12), Vector3(x + s, h + s * 1.2, z - 0.05), Vector3(x - s, h + s * 1.2, z - 0.05), u + Vector2(0, 0.246), u + Vector2(0.246, 0.246), u + Vector2(0.246, 0), u, Color(0.8, 0.8, 0.8, 0.1), Color(1, 1, 1, 0.5))

func _flats(w: float) -> void:
	_start("flats", w, rng.randf_range(10.0, 13.0)); p.setback = 3.0
	var floors := rng.randi_range(3, 4); var g := 2.9
	## Open parking under the block, on pillars.
	var bays := maxi(2, int(roundf(w / 3.3)))
	p.core.wall(0, w, 0, g, -5.0, Color(0.42, 0.39, 0.35), MeshBuf.PLASTER)
	for i in bays + 1: p.core.box(Vector3(clampf(w * i / bays - 0.2, 0, w - 0.4), 0, -0.45), Vector3(clampf(w * i / bays - 0.2, 0, w - 0.4) + 0.4, g, 0), wall_col, skin, "d")
	p.core.quad(Vector3(0, g, -5), Vector3(w, g, -5), Vector3(w, g, 0), Vector3(0, g, 0), Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), MeshBuf.lay(DARK * 2.2, MeshBuf.CONCRETE), MeshBuf.lay(DARK * 2.6, MeshBuf.CONCRETE))
	_shell(0, g + floors * FLOOR, wall_col, skin)
	var alt := wall_col.lerp(trim_col, 0.45)
	for f in floors:
		var y := g + f * FLOOR
		_band(y, 0.06)
		for i in bays:
			var a := w * i / bays; var b := w * (i + 1) / bays
			_open_front(y, y + FLOOR, a, b, 0.0, alt if i % 2 == 0 else wall_col)
			if i % 2 == 0: _balcony(a + 0.15, b - 0.15, y + 0.02, 1.3)
			else:
				_window(a + (b - a) * 0.5 - 0.7, y + 0.95, 1.4, 1.3)
				if rng.randf() < 0.35: _ac(a + 0.3, y + 0.15)
	for i in bays: if i % 2 == 0: _pipe(w * (i + 1) / bays, 0.2, g + floors * FLOOR)
	_roof(g + floors * FLOOR)
	_gate_wall(w, p.setback)

func _house(w: float) -> void:
	_start("house", w, rng.randf_range(8.0, 10.0)); p.setback = 2.6
	var floors := rng.randi_range(1, 2); var g := 3.4
	_shell(0, g + floors * FLOOR, wall_col, skin); _open_front(0, g, 0, w)
	_steps(w * 0.2, w * 0.2 + 1.6, 0.4); _doorway(w * 0.2 + 0.2, 1.1, 2.1, 0.4, false); _window(w * 0.6, 1.2, 1.5, 1.3)
	for f in floors:
		var y := g + f * FLOOR
		_open_front(y, y + FLOOR, 0, w); _band(y)
		_balcony(w * 0.08, w * 0.55, y + 0.02); _window(w * 0.66, y + 0.95, 1.4, 1.3)
		if rng.randf() < 0.5: _ac(w * 0.7, y + 0.15)
	_roof(g + floors * FLOOR); _gate_wall(w, p.setback)

## Plain block for the second row, seen only over the roofs in front.
func _backdrop(w: float) -> void:
	_start("backdrop", w, rng.randf_range(9.0, 14.0))
	var floors := rng.randi_range(3, 5); var h := 1.0 + floors * FLOOR
	_shell(0, h, wall_col, skin); _open_front(0, h, 0, w)
	var bays := maxi(2, int(roundf(w / 3.2)))
	for f in floors:
		for i in bays:
			var a := w * (i + 0.5) / bays; var y := 1.0 + f * FLOOR + 0.9
			for s in 2:
				var z := 0.03 if s == 0 else -p.d - 0.03; var hw := 0.7 if s == 0 else -0.7
				p.core.pic(Vector3(a - hw, y, z), Vector3(a + hw, y, z), Vector3(a + hw, y + 1.3, z), Vector3(a - hw, y + 1.3, z), MeshBuf.lay(Color.WHITE, MeshBuf.WINDOW))
	_roof(h)
